RSpec.describe "filters a controller sets in its index", type: :request do
  include_context "with a blog"

  let(:controller) { ActiveAdmin.application.namespace(:admin).resource_for(Locker).controller }

  before do
    sign_in admin
    Locker.create!(label: "Alpha")
    Locker.create!(label: "Beta")
    controller.class_eval do
      def index
        params[:q] ||= {label_cont: "Al"}
        super
      end
    end
  end

  after { controller.remove_method(:index) }

  def labels = json["rows"].map { it.dig("cells", "label", "text") || it.dig("cells", "label") }

  it "echoes the filters it applied, so the client can show them" do
    api_get("/api/admin/lockers", schema: "IndexResponse")

    expect(json["meta"]["q"]).to eq("label_cont" => "Al")
    expect(json["rows"].size).to eq(1)
  end

  it "echoes what the request asked for alongside it" do
    api_get("/api/admin/lockers", {q: {label_cont: "Be"}}, schema: "IndexResponse")

    expect(json["meta"]["q"]).to eq("label_cont" => "Be")
  end

  it "lets an explicit blank clear the default" do
    api_get("/api/admin/lockers", {q: {label_cont: ""}}, schema: "IndexResponse")

    expect(json["meta"]).not_to have_key("q")
    expect(json["rows"].size).to eq(2)
  end
end
