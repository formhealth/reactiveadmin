require Rails.root.join("lib/dummy_tokens")

ReactiveAdmin.configure do |config|
  config.namespace = :admin
  config.mount_path = "/api"
  config.auth = ReactiveAdmin::Auth.any(ReactiveAdmin::Auth::Session.new, ReactiveAdmin::Auth::Bearer.new { |token, _request| DummyTokens.resolve(token) })
  config.mcp.enabled = true
  # Drawn so the OAuth specs can switch it on; off, every OAuth path answers 404.
  config.mcp.oauth.issuer = "http://www.example.com"
  config.mcp.oauth.clients = {"https://client.example/oauth/metadata.json" => "Example Client", "pinned-client" => {name: "Pinned", redirect_path: "/callback"}}
  config.mcp.oauth.find_user = ->(id) { AdminUser.find_by(id:) }
  config.mcp.oauth.eligible = ->(_user, request:, consented_at:) { true }
  # The packaged-gem smoke test serves the client under another prefix too.
  config.ui.asset_prefix = ENV["REACTIVEADMIN_ASSET_PREFIX"] if ENV["REACTIVEADMIN_ASSET_PREFIX"].present?
  # Serves a built client (`RA_OUT_DIR=... pnpm build:host`) for trying the UI switch against the dummy app.
  if ENV["REACTIVEADMIN_UI_ASSETS"]
    config.ui.available = ->(_user) { true }
    config.ui.client_assets = ENV["REACTIVEADMIN_UI_ASSETS"]
  end
end

ReactiveAdmin.api_guard(:admin_role) { |user, _request| user&.role == "admin" }

ReactiveAdmin.option_sources do
  source :authors, -> { Author.all }, label: :name, search: [:name, :email]
  source :posts, -> { Post.all }, label: :title, search: [:title]
end
