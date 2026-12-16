RSpec.describe "a show panel that raises", type: :request do
  include_context "with a blog"

  let(:config) { ActiveAdmin.application.namespace(:admin).resource_for(Memo) }
  let!(:memo) do
    Memo.create!(title: "Handoff", summary: "sensitive-summary", payload: {"note" => "sensitive-payload"}, secret: "sensitive-secret",
      priority: :high, author: alice)
  end
  let(:member) { "/api/admin/memos/#{memo.id}" }
  let(:degraded) { json["degraded"].to_a }

  def show(&block) = config.set_page_presenter(:show, ActiveAdmin::PagePresenter.new(&block))

  def value_status(field)
    api_get("#{member}/_value", field:)
    response.status
  end

  # Index and form leave the attributes out, so only the show page can allow `_value`.
  before do
    sign_in admin
    ReactiveAdmin.config.value_token = false
    config.set_page_presenter(:index, ActiveAdmin::PagePresenter.new(as: :table) { column :title })
    config.set_page_presenter(:form, ActiveAdmin::PagePresenter.new { |f| f.inputs { f.input :title } })
  end

  after do
    %i[index show form].each { config.page_presenters.delete(it) }
    ReactiveAdmin.config.value_token = true
  end

  describe "between panels that render" do
    before do
      show do
        attributes_table { row :title }
        panel "External" do
          attributes_table_for(resource) do
            row :summary
            row :payload
          end
          para "secret draft detail"
          raise "secret draft detail"
        end
        panel("After") { para "Still here" }
      end
    end

    it "keeps the other panels and puts a placeholder in the failed one's place" do
      api_get(member, schema: "ShowResponse")

      expect(json["layout"].pluck("type")).to eq(%w[panel error panel])
      expect(nodes_of(json["layout"], "attributes_table").size).to eq(1)
      expect(json["layout"][1]).to eq("type" => "error", "label" => "Couldn't display this section", "section" => true)
      expect(response.body).to include("Handoff", "Still here")
      expect(response.body).not_to include("sensitive-summary", "secret draft")
      expect(degraded).to contain_exactly("kind" => "panel_failed", "where" => "show/panel[2]", "reason" => "Section raised RuntimeError; left out")
    end

    it "serves no _value for an attribute of the failed panel" do
      expect(value_status("payload")).to eq(404)
    end
  end

  it "serves _value for an attribute of a panel that rendered" do
    show do
      attributes_table { row :payload }
      panel("External") { raise "secret draft detail" }
    end

    expect(value_status("payload")).to eq(200)
  end

  it "names each failed element by its position" do
    show do
      panel("One") { raise "secret draft detail" }
      panel("Two") { para "Still here" }
      panel("Three") { raise "secret draft detail" }
    end
    api_get(member, schema: "ShowResponse")

    expect(json["layout"].pluck("type")).to eq(%w[error panel error])
    expect(degraded.pluck("where")).to eq(["show/panel[1]", "show/panel[3]"])
  end

  it "isolates a top-level `columns` as one unit" do
    show do
      columns do
        column { attributes_table_for(resource) { row :summary } }
        column { raise "secret draft detail" }
      end
      attributes_table { row :title }
    end
    api_get(member, schema: "ShowResponse")

    expect(json["layout"].first).to include("type" => "error")
    expect(response.body).to include("Handoff")
    expect(response.body).not_to include("sensitive-summary")
    expect(degraded.pluck("where")).to eq(["show/columns[1]"])
  end

  {
    "access denied" => [-> { ActiveAdmin::AccessDenied.new(nil, :read, nil) }, :forbidden],
    "not authorized (Pundit)" => [-> { Pundit::NotAuthorizedError.new("no") }, :forbidden],
    "record not found" => [-> { ActiveRecord::RecordNotFound.new("gone") }, :not_found]
  }.each do |name, (error, status)|
    it "keeps #{name} raised in a panel as #{status}" do
      raising = error
      show do
        attributes_table { row :title }
        panel("External") { raise raising.call }
      end
      api_get(member)

      expect(response).to have_http_status(status)
      expect(json).not_to have_key("degraded")
    end
  end

  it "still blanks the page when the block raises outside any panel" do
    show do
      attributes_table { row :title }
      raise "secret draft detail"
    end
    api_get(member, schema: "ShowResponse")

    expect(nodes_of(json["layout"], "attributes_table")).to be_empty
    expect(degraded.pluck("kind")).to eq(["show_block_failed"])
  end
end
