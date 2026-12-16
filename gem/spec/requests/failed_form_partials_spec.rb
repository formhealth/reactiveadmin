RSpec.describe "a form partial or page form that raises", type: :request do
  include_context "with a blog"

  let(:sketch) { Sketch.create!(title: "Draft") }
  let(:memo_config) { ActiveAdmin.application.namespace(:admin).resource_for(Memo) }
  let(:memo) { Memo.create!(title: "Handoff", priority: :high, author: alice) }

  errors = {
    "access denied" => [-> { ActiveAdmin::AccessDenied.new(nil, :read, nil) }, :forbidden],
    "not authorized (Pundit)" => [-> { Pundit::NotAuthorizedError.new("no") }, :forbidden],
    "record not found" => [-> { ActiveRecord::RecordNotFound.new("gone") }, :not_found]
  }

  before { sign_in admin }

  describe "an error the API answers" do
    errors.each do |name, (error, status)|
      it "keeps #{name} raised in a `form partial:` as #{status}" do
        allow(ReactiveAdmin::TemplateForm).to receive(:recording).and_raise(error.call)

        api_get("/api/admin/sketches/new")

        expect(response).to have_http_status(status)
        expect(json).not_to have_key("degraded")
      end

      # Page content that raises falls back to embedding the classic page, which answers the error itself.
      it "leaves #{name} raised in a page's form to the classic page" do
        allow_any_instance_of(ReactiveAdmin::TemplateForm::Recorder).to receive(:inputs).and_raise(error.call)

        api_get("/api/admin/_pages/broadcasts")

        expect(json["layout"]).to contain_exactly(include("type" => "iframe"))
        expect(json["degraded"].pluck("kind")).to eq(["page_iframe_fallback"])
      end

      it "keeps #{name} raised in a form inside a show block as #{status}" do
        memo_config.set_page_presenter(:show, ActiveAdmin::PagePresenter.new do |memo|
          panel "Retitle" do
            active_admin_form_for memo, url: admin_memo_path(memo), method: :patch do |f|
              f.inputs { f.input :title }
            end
          end
        end)
        allow_any_instance_of(ReactiveAdmin::TemplateForm::Recorder).to receive(:inputs).and_raise(error.call)

        api_get("/api/admin/memos/#{memo.id}")

        expect(response).to have_http_status(status)
        expect(json).not_to have_key("degraded")
      ensure
        memo_config.page_presenters.delete(:show)
      end
    end
  end

  describe "a partial that fails to render" do
    before { allow(ReactiveAdmin::TemplateForm).to receive(:recording).and_raise("secret draft detail") }

    it "refuses create and update" do
      expect { api(:post, "/api/admin/sketches", {sketch: {title: "New"}}) }.not_to change(Sketch, :count)
      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to include("code" => "unsupported")

      api(:patch, "/api/admin/sketches/#{sketch.id}", {sketch: {title: "Changed"}, lock: lock_of(sketch)})
      expect(response).to have_http_status(:unprocessable_content)
      expect(sketch.reload.title).to eq("Draft")
    end

    it "refuses a write through a stand-in record" do
      allow(ReactiveAdmin::FormPayload).to receive(:record_for).and_raise(ActiveModel::UnknownAttributeError.new(Sketch.new, "x"))

      expect { api(:post, "/api/admin/sketches", {sketch: {title: "New"}}) }.not_to change(Sketch, :count)
      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to include("code" => "unsupported")
    end
  end
end
