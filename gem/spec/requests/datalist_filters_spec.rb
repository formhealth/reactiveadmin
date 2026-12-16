RSpec.describe "datalist filters and custom filter inputs", type: :request do
  include_context "with a blog"

  let(:filters) { by_key(api_get("/api/admin/sketches/_meta", schema: "ResourceMeta")["filters"], "name") }

  before do
    sign_in admin
    %w[Final Draft].each { Sketch.create!(title: it) }
  end

  def ids(params) = api_get("/api/admin/sketches", q: params)["rows"].map { it["id"] }

  it "inlines an array `collection:` as a typeahead filtering with `_eq`" do
    expect(filters["body"]).to include("control" => "typeahead", "param" => "body_eq", "options" => [{"label" => "Alpha", "value" => "Alpha"}, {"label" => "Beta", "value" => "Beta"}])
    expect(filters["body"]).not_to have_key("options_path")
  end

  it "inlines a lambda `collection:`, keeping a predicate the name already has" do
    expect(filters["title_cont"]).to include("control" => "typeahead", "param" => "title_cont")
    expect(filters["title_cont"]["options"].pluck("value")).to eq(%w[Draft Final])
  end

  it "searches a lambda returning records through _options" do
    expect(filters["id"]).to include("control" => "typeahead", "param" => "id_eq", "options" => [], "options_path" => "/api/admin/sketches/_options?context=filter&field=id")

    api_get("/api/admin/sketches/_options", {context: "filter", field: "id", term: "Dra"}, schema: "OptionsResponse")
    expect(json["options"].pluck("label")).to eq(["Draft"])
  end

  it "types a custom filter input class by the built-in input it subclasses" do
    expect(filters["weight"]).to include("control" => "select", "param" => "weight_eq", "options" => [1, 2, 3].map { {"label" => it.to_s, "value" => it.to_s} })
  end

  it "filters by the chosen value" do
    draft = Sketch.find_by!(title: "Draft")
    expect(ids(title_cont: "Dra")).to eq([draft.id.to_s])
    expect(ids(id_eq: draft.id)).to eq([draft.id.to_s])
  end

  it "drops a filter whose input class is unknown, and says so" do
    config = ActiveAdmin.application.namespace(:admin).resource_for(Sketch)
    config.add_filter(:title_start, as: :no_such)
    seen = []
    subscriber = ActiveSupport::Notifications.subscribe("degraded.reactiveadmin") { |*, payload| seen << payload }
    meta = api_get("/api/admin/sketches/_meta")

    expect(meta["filters"].pluck("name")).not_to include("title_start")
    expect(seen).to include(a_hash_including(kind: "filter_dropped", where: "index/filter[title_start]"))
  ensure
    ActiveSupport::Notifications.unsubscribe(subscriber)
    config.remove_filter(:title_start)
  end
end
