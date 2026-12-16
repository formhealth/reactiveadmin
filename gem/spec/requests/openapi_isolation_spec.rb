RSpec.describe "_openapi with a resource that can't be probed", type: :request do
  include_context "with a blog"

  let(:config) { ActiveAdmin.application.namespace(:admin).resource_for(Memo) }
  let(:seen) { [] }

  def operation(suffix, verb) = json["paths"].find { |path, _| path.end_with?(suffix) }&.last&.dig(verb)

  around do |example|
    subscriber = ActiveSupport::Notifications.subscribe("degraded.reactiveadmin") { |*, payload| seen << payload }
    example.run
  ensure
    ActiveSupport::Notifications.unsubscribe(subscriber)
    config.page_presenters.delete(:form)
  end

  before { sign_in admin }

  # A section that raises inside wrapper elements used to leave Arbre's open elements behind, so a
  # wrapper became its own child and rendering it overflowed the stack.
  it "documents a form whose section raises inside wrappers, with the other sections" do
    config.set_page_presenter(:form, ActiveAdmin::PagePresenter.new do |f|
      div(class: "flex") do
        div do
          inputs { input :summary, hint: undefined_helper.to_s }
          inputs { input :title }
          actions
        end
      end
    end)

    api_get("/api/admin/_openapi")

    expect(response).to have_http_status(:ok)
    body = operation("/memos", "post").dig("requestBody", "content", "application/json", "schema")
    expect(body).to be_present
    expect(seen.pluck(:where)).not_to include("openapi/memos/form")
  end

  it "shows the same form, with the failed section unavailable" do
    config.set_page_presenter(:form, ActiveAdmin::PagePresenter.new do |f|
      div(class: "flex") do
        div do
          inputs { input :summary, hint: undefined_helper.to_s }
          inputs { input :title }
        end
      end
    end)

    api_get("/api/admin/memos/new", schema: "FormResponse")

    expect(response).to have_http_status(:ok)
    expect(fields_of(json["form"])).to have_key("title")
    expect(seen.pluck(:kind)).to include("form_section_failed")
  end

  it "documents a form that recurses without end generically, and every other resource as usual" do
    config.set_page_presenter(:form, ActiveAdmin::PagePresenter.new do |f|
      deeper = ->(n) { deeper.call(n + 1) }
      f.inputs { deeper.call(0) }
    end)

    api_get("/api/admin/_openapi")

    expect(response).to have_http_status(:ok)
    expect(operation("/memos", "post")).to be_present
    expect(operation("/notes", "post").dig("requestBody", "content")).to be_present
    expect(seen).to include(a_hash_including(kind: "openapi_degraded", where: "openapi/memos/form"))
  end

  it "lets the doctor name a form that recurses without end" do
    config.set_page_presenter(:form, ActiveAdmin::PagePresenter.new do |f|
      deeper = ->(n) { deeper.call(n + 1) }
      f.inputs { deeper.call(0) }
    end)

    row = ReactiveAdmin::Doctor.run(user: admin)[:resources].find { it[:key] == "memos" }

    expect(row[:failures]).to include(a_string_starting_with("form SystemStackError"))
  end

  it "leaves out a resource whose document overflows the stack, not the whole document" do
    allow_any_instance_of(ReactiveAdmin::OpenApi::ResourceDoc).to receive(:call).and_wrap_original do |original, *args|
      raise SystemStackError, "stack level too deep" if original.receiver.instance_variable_get(:@key) == "memos"

      original.call(*args)
    end

    api_get("/api/admin/_openapi")

    expect(response).to have_http_status(:ok)
    expect(operation("/memos", "post")).to be_nil
    expect(operation("/notes", "post")).to be_present
    expect(seen).to include(a_hash_including(kind: "openapi_document_dropped", where: "openapi/memos"))
  end
end
