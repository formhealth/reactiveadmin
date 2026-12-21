RSpec.describe "custom inputs without a typed control", type: :request do
  include_context "with a blog"

  let(:secret) { "Stored body #{SecureRandom.hex(4)}" }
  let(:no_reveal) { bearer(token_for(admin, scopes: %w[admin:read admin:write])) }
  let(:reveal) { bearer(token_for(admin, scopes: %w[admin:read admin:reveal])) }

  before { first_post.update!(body: secret) }

  def fields = json["form"]["sections"].flat_map { it["fields"].to_a }

  describe "a custom input with no typed control" do
    def body_field(headers)
      api_get("/api/admin/posts/#{first_post.id}/annotate", headers:)
      fields.find { it["name"] == "body" }
    end

    it "is blank for a token without the reveal scope" do
      expect(body_field(no_reveal)).to include("control" => "html", "value" => "")
      expect(response.body).not_to include(secret)
    end

    it "keeps its html for a token with the reveal scope and for a session" do
      expect(body_field(reveal)["value"]).to include(secret)

      sign_in admin
      expect(body_field({})["value"]).to include(secret)
    end

    it "keeps its html when the reveal scope is configured off" do
      original = ReactiveAdmin.config.mcp.reveal_scope
      ReactiveAdmin.config.mcp.reveal_scope = nil

      expect(body_field(no_reveal)["value"]).to include(secret)
    ensure
      ReactiveAdmin.config.mcp.reveal_scope = original
    end
  end
end
