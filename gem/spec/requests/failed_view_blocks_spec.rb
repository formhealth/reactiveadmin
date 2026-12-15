RSpec.describe "a view block that raises", type: :request do
  include_context "with a blog"

  let(:config) { ActiveAdmin.application.namespace(:admin).resource_for(Memo) }
  let!(:memo) do
    Memo.create!(title: "Handoff", summary: "sensitive-summary", payload: {"note" => "sensitive-payload"}, secret: "sensitive-secret",
      priority: :high, author: alice)
  end
  let(:member) { "/api/admin/memos/#{memo.id}" }
  let(:sentinels) { %w[sensitive-summary sensitive-payload sensitive-secret secret\ draft] }
  let(:degraded) { json["degraded"].to_a }
  let(:paths) { {index: "/api/admin/memos", show: member, form: "#{member}/edit"} }

  # The other two views stay valid, so what they show can't stand in for what the failed one leaks.
  def fail_view(kind, &block)
    valid = {
      index: proc { column :title },
      show: proc { attributes_table { row :title } },
      form: proc { |f| f.inputs { f.input :title } }
    }
    valid[kind] = block
    valid.each { |name, body| config.set_page_presenter(name, ActiveAdmin::PagePresenter.new(**((name == :index) ? {as: :table} : {}), &body)) }
  end

  before { sign_in admin }

  after { %i[index show form].each { config.page_presenters.delete(it) } }

  {
    "after declaring a column" => proc {
      column :title
      raise "secret draft detail"
    },
    "before any column" => proc { raise "secret draft detail" }
  }.each do |name, block|
    describe "the index block, #{name}" do
      before { fail_view(:index, &block) }

      it "shows no columns, and cells for none, rather than the model's defaults" do
        api_get("/api/admin/memos", schema: "IndexResponse")

        expect(json["columns"]).to eq([])
        expect(json["rows"]).not_to be_empty
        expect(json["rows"].pluck("cells")).to all(eq({}))
        expect(response.body).not_to include(*sentinels)
      end

      it "reports the block's class and nothing else" do
        api_get("/api/admin/memos", schema: "IndexResponse")

        expect(degraded).to include("kind" => "index_block_failed", "where" => "index", "reason" => "Index block raised RuntimeError; columns left out")
        expect(degraded.to_json).not_to include("secret", "Handoff")
      end

      it "refuses a sort the page doesn't offer" do
        api_get("/api/admin/memos", order: "priority_asc")

        expect(response).to have_http_status(:bad_request)
      end

      it "refuses an export that would take the model's columns" do
        api_get("/api/admin/memos.csv")

        expect(response).to have_http_status(:unprocessable_content)
        expect(json["message"]).to include("index block")
        expect(response.body).not_to include(*sentinels)
      end

      it "leaves the columns out of the OpenAPI document" do
        api_get("/api/admin/_openapi")

        expect(response.body).not_to include("attribute `summary`", "attribute `payload`")
      end

      it "serves no attribute through _value" do
        ReactiveAdmin.config.value_token = false
        %w[summary payload title].each do |field|
          api_get("#{member}/_value", field:)
          expect(response).to have_http_status(:not_found), field
        end
      ensure
        ReactiveAdmin.config.value_token = true
      end
    end
  end

  {
    "after a row" => proc {
      attributes_table { row :summary }
      raise "secret draft detail"
    },
    "before any row" => proc { raise "secret draft detail" }
  }.each do |name, block|
    describe "the show block, #{name}" do
      before { fail_view(:show, &block) }

      it "shows no attributes rather than the model's defaults" do
        api_get(member, schema: "ShowResponse")

        expect(nodes_of(json["layout"], "attributes_table")).to be_empty
        expect(response.body).not_to include(*sentinels)
        expect(degraded).to include("kind" => "show_block_failed", "where" => "show", "reason" => "Show block raised RuntimeError; attributes left out")
        expect(degraded.to_json).not_to include("secret")
      end

      it "serves no attribute through _value, not even one rendered before the raise" do
        ReactiveAdmin.config.value_token = false
        api_get("#{member}/_value", field: "summary")

        expect(response).to have_http_status(:not_found)
      ensure
        ReactiveAdmin.config.value_token = true
      end
    end
  end

  {
    "after an input" => proc { |f|
      f.inputs { f.input :summary }
      raise "secret draft detail"
    },
    "before any input" => proc { |_f| raise "secret draft detail" }
  }.each do |name, block|
    describe "the form block, #{name}" do
      before { fail_view(:form, &block) }

      it "shows no fields and stays unsubmittable, rather than the model's defaults" do
        api_get("#{member}/edit", schema: "FormResponse")

        expect(fields_of(json["form"])).to be_empty
        expect(json["submittable"]).to be(false)
        expect(response.body).not_to include(*sentinels)
        expect(degraded).to include("kind" => "form_block_failed", "where" => "form", "reason" => "Form block raised RuntimeError; fields left out")
        expect(degraded.to_json).not_to include("secret")
      end

      it "offers no options" do
        api_get("/api/admin/memos/_options", field: "author", context: "form")

        expect(response).to have_http_status(:not_found)
      end

      it "refuses to write through it, even as a stand-in record" do
        allow(ReactiveAdmin::FormPayload).to receive(:record_for).and_raise(ActiveModel::UnknownAttributeError.new(Memo.new, "x"))
        expect { api(:post, "/api/admin/memos", {memo: {title: "New"}}) }.not_to change(Memo, :count)
        expect(response).to have_http_status(:unprocessable_content)
        expect(json).to include("code" => "unsupported")

        api(:patch, member, {memo: {title: "Changed"}, lock: lock_of(memo)})
        expect(memo.reload.title).to eq("Handoff")
      end
    end
  end

  describe "an error the API answers" do
    errors = {
      "access denied" => [-> { ActiveAdmin::AccessDenied.new(nil, :read, nil) }, :forbidden],
      "not authorized (Pundit)" => [-> { Pundit::NotAuthorizedError.new("no") }, :forbidden],
      "record not found" => [-> { ActiveRecord::RecordNotFound.new("gone") }, :not_found]
    }

    %i[index show form].each do |kind|
      errors.each do |name, (error, status)|
        [false, true].each do |in_template|
          it "keeps #{name} raised in the #{kind} block#{" (inside a template error)" if in_template} as #{status}" do
            block = proc do
              raise error.call
            rescue
              raise ActionView::Template::Error.new(nil) if in_template
              raise
            end
            fail_view(kind, &block)
            api_get(paths.fetch(kind))

            expect(response).to have_http_status(status)
            expect(json).not_to have_key("degraded")
          end
        end
      end
    end
  end

  describe "a block that rescues one of those errors and raises its own" do
    %i[index show form].each do |kind|
      it "degrades the #{kind} view rather than failing it" do
        fail_view(kind) do
          Memo.find(0)
        rescue ActiveRecord::RecordNotFound
          raise "lookup failed"
        end
        api_get(paths.fetch(kind))

        expect(response).to have_http_status(:ok)
        expect(degraded.pluck("kind")).to include("#{kind}_block_failed")
      end
    end
  end

  it "drops a submit confirm recorded before the form block raised" do
    fail_view(:form) do |f|
      f.actions { f.action :submit, button_html: {data: {confirm: "Save sensitive-summary?"}} }
      raise "secret draft detail"
    end
    api_get("#{member}/edit", schema: "FormResponse")

    expect(json["form"]).not_to have_key("submit_confirm")
    expect(response.body).not_to include(*sentinels)
  end

  it "documents a form whose block raises an error the API answers as unsubmittable" do
    fail_view(:form) { |_f| raise ActiveRecord::RecordNotFound }
    api_get("/api/admin/_openapi")

    create = json["paths"].find { |path, _| path.end_with?("/memos") }.last["post"]
    expect(create["description"]).to include("can't be submitted through the API")
  end

  it "leaves a resource with no index block on its secure defaults" do
    api_get("/api/admin/memos", schema: "IndexResponse")

    expect(json["columns"].pluck("key")).to include("title", "summary")
    expect(degraded.pluck("kind")).not_to include("index_block_failed")
  end
end
