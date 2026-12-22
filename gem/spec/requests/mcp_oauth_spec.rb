RSpec.describe "MCP OAuth", type: :request do
  let(:admin) { create_admin }
  let(:client_id) { "https://client.example/oauth/metadata.json" }
  let(:redirect_uri) { "http://127.0.0.1:54321/callback" }
  let(:verifier) { SecureRandom.urlsafe_base64(48) }
  let(:challenge) { Base64.urlsafe_encode64(Digest::SHA256.digest(verifier), padding: false) }
  let(:resource) { "http://www.example.com/api/admin/_mcp" }
  let(:authorize_params) do
    {client_id:, redirect_uri:, response_type: "code", code_challenge: challenge, code_challenge_method: "S256",
     scope: "admin:read", resource:, state: "xyz"}
  end
  let(:oauth) { ReactiveAdmin.config.mcp.oauth }
  let(:events) { [] }

  around do |example|
    config = ReactiveAdmin.config
    saved = [oauth.enabled, oauth.eligible, config.auth]
    oauth.enabled = true
    config.auth = ReactiveAdmin::Auth.any(ReactiveAdmin::Auth::Session.new, ReactiveAdmin::Mcp::OAuth.bearer)
    subscriber = ReactiveAdmin::Audit.subscribe { events << it }
    example.run
  ensure
    ActiveSupport::Notifications.unsubscribe(subscriber)
    oauth.enabled, oauth.eligible, config.auth = saved
    Rails.cache.clear
  end

  def query(url) = Rack::Utils.parse_query(URI(url).query)

  def consent_reference
    get "/oauth/authorize", params: authorize_params
    query(response.location)["mcp_request"]
  end

  def approve(decision = "allow", reference: consent_reference)
    sign_in admin
    post "/oauth/authorize", params: {mcp_request: reference, decision:}
    response.location
  end

  def code = query(approve)["code"]

  def redeem(code, **overrides)
    post "/oauth/token", params: {grant_type: "authorization_code", code:, client_id:, redirect_uri:, code_verifier: verifier, resource:}.merge(overrides)
    response.parsed_body
  end

  def access_token
    token = redeem(code)["access_token"]
    reset!
    token
  end

  describe "discovery" do
    it "publishes authorization server and protected resource metadata built from the issuer" do
      get "/.well-known/oauth-authorization-server", headers: {"Host" => "evil.example"}

      expect(response.parsed_body).to include("issuer" => "http://www.example.com", "authorization_endpoint" => "http://www.example.com/oauth/authorize",
        "token_endpoint" => "http://www.example.com/oauth/token", "code_challenge_methods_supported" => ["S256"], "grant_types_supported" => ["authorization_code"],
        "scopes_supported" => ["admin:read"], "client_id_metadata_document_supported" => true, "authorization_response_iss_parameter_supported" => true)

      get "/.well-known/oauth-protected-resource/api/admin/_mcp"

      expect(response.parsed_body).to eq("resource" => resource, "authorization_servers" => ["http://www.example.com"], "scopes_supported" => ["admin:read"], "bearer_methods_supported" => ["header"])
    end

    it "describes only the MCP endpoint as a protected resource" do
      get "/.well-known/oauth-protected-resource"
      expect(response).to have_http_status(:ok)

      get "/.well-known/oauth-protected-resource/api/admin/posts"
      expect(response).to have_http_status(:not_found)
    end

    it "points the MCP endpoint's 401 at the protected resource metadata" do
      post "/api/admin/_mcp", params: "{}", headers: {"CONTENT_TYPE" => "application/json"}

      expect(response).to have_http_status(:unauthorized)
      expect(response.headers["WWW-Authenticate"]).to eq('Bearer resource_metadata="http://www.example.com/.well-known/oauth-protected-resource/api/admin/_mcp"')
    end

    it "answers 404 everywhere while switched off" do
      oauth.enabled = -> { false }

      get "/.well-known/oauth-authorization-server"
      expect(response).to have_http_status(:not_found)
      get "/oauth/authorize", params: authorize_params
      expect(response).to have_http_status(:not_found)
      post "/oauth/token"
      expect(response).to have_http_status(:not_found)
      post "/oauth/authorize", params: {mcp_request: "x", decision: "allow"}
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "the authorization request" do
    it "sends the admin to the consent page with the request sealed, writing nothing to the session" do
      get "/oauth/authorize", params: authorize_params

      expect(response).to redirect_to(%r{\Ahttp://www.example.com/admin/mcp_access\?mcp_request=})
      expect(query(response.location).keys).to eq ["mcp_request"]
      expect(response.headers["Set-Cookie"]).to be_nil
      expect(response.headers["Cache-Control"]).to include("no-store")
    end

    it "takes a missing scope as the read scope and the resource as optional" do
      get "/oauth/authorize", params: authorize_params.except(:scope, :resource)

      expect(response).to redirect_to(%r{/admin/mcp_access\?})
    end

    {
      "an unknown client" => {client_id: "https://other.example/meta.json"},
      "a non-loopback redirect" => {redirect_uri: "https://evil.example/callback"},
      "a loopback lookalike" => {redirect_uri: "http://127.0.0.1@evil.example/callback"},
      "an oversized state" => {state: "s" * 513},
      "a repeated parameter" => {state: %w[a b]}
    }.each do |name, params|
      it "refuses #{name} in place, without redirecting" do
        get "/oauth/authorize", params: authorize_params.merge(params)

        expect(response).to have_http_status(:bad_request)
        expect(response.location).to be_nil
      end
    end

    it "leaves requests naming an unknown client out of the audit trail" do
      get "/oauth/authorize", params: authorize_params.merge(client_id: "https://other.example/meta.json")

      expect(events).to be_empty
    end

    it "returns a whitespace state verbatim, on errors and after approval" do
      get "/oauth/authorize", params: authorize_params.merge(state: "  ", response_type: "token")
      expect(query(response.location)).to include("state" => "  ")

      authorize_params[:state] = "  "
      expect(query(approve)).to include("state" => "  ", "code" => be_present)
    end

    it "measures state in bytes" do
      get "/oauth/authorize", params: authorize_params.merge(state: "é" * 257)

      expect(response).to have_http_status(:bad_request)
    end

    it "holds a pinned client to its callback path" do
      get "/oauth/authorize", params: authorize_params.merge(client_id: "pinned-client", redirect_uri: "http://127.0.0.1:1/other")

      expect(response).to have_http_status(:bad_request)
    end

    {
      "plain PKCE" => [{code_challenge_method: "plain"}, "invalid_request"],
      "another scope" => [{scope: "admin:write"}, "invalid_scope"],
      "another resource" => [{resource: "http://www.example.com/api/admin/posts"}, "invalid_target"],
      "an opaque resource" => [{resource: "urn:example"}, "invalid_target"],
      "another response type" => [{response_type: "token"}, "unsupported_response_type"]
    }.each do |name, (params, error)|
      it "sends #{name} back to the client as #{error}" do
        get "/oauth/authorize", params: authorize_params.merge(params)

        expect(response.location).to start_with("#{redirect_uri}?")
        expect(query(response.location)).to include("error" => error, "state" => "xyz", "iss" => "http://www.example.com")
        expect(events.last).to have_attributes(kind: "oauth_rejected", outcome: "rejected", client_id:)
      end
    end
  end

  describe "the consent page" do
    it "asks the signed-in admin, showing the client and the exact callback" do
      reference = consent_reference
      sign_in admin
      api_get("/api/admin/_pages/mcp_access?mcp_request=#{reference}")

      text = response.body
      expect(text).to include("Example Client wants read-only access to the admin as", "127.0.0.1:54321/callback", "Only approve if you just started this")
      expect(nodes_of(json["layout"], "action").pluck("action")).to contain_exactly(
        include("label" => "Authorize", "navigate" => true, "method" => "post", "href" => "http://www.example.com/oauth/authorize", "params" => {"mcp_request" => reference, "decision" => "allow"}),
        include("label" => "Deny", "navigate" => true, "params" => {"mcp_request" => reference, "decision" => "deny"})
      )
    end

    it "can't be framed in the classic admin" do
      reference = consent_reference
      sign_in admin
      get "/admin/mcp_access", params: {mcp_request: reference}

      expect(response.body).to include("Authorize")
      expect(response.headers["X-Frame-Options"]).to eq "DENY"
    end

    it "says a tampered or expired request expired" do
      reference = consent_reference
      sign_in admin

      api_get("/api/admin/_pages/mcp_access?mcp_request=#{reference}x")
      expect(response.body).to include("This request expired.")

      travel(11.minutes) { api_get("/api/admin/_pages/mcp_access?mcp_request=#{reference}") }
      expect(response.body).to include("This request expired.")
    end

    it "offers no buttons to an admin the host won't let approve" do
      oauth.eligible = ->(_user, request:, consented_at:) { request.nil? }
      reference = consent_reference
      sign_in admin
      api_get("/api/admin/_pages/mcp_access?mcp_request=#{reference}")

      expect(response.body).to include("You can't approve MCP access right now.")
      expect(nodes_of(json["layout"], "action")).to be_empty
    end

    it "is closed to tokens and agents" do
      token = access_token

      get "/api/admin/_pages/mcp_access", headers: {"Authorization" => "Bearer #{token}", "Accept" => "application/vnd.reactiveadmin+json"}
      expect(response).to have_http_status(:unauthorized)
      expect(call_tool("get_page", {page: "mcp_access"}, token:)).to match(/Unknown page/)
    end
  end

  describe "approving" do
    it "redirects to the callback with a code, the state and the issuer" do
      location = approve

      expect(response).to have_http_status(:see_other)
      expect(location).to start_with("#{redirect_uri}?")
      expect(query(location)).to include("code" => be_present, "state" => "xyz", "iss" => "http://www.example.com")
      expect(events.last).to have_attributes(kind: "oauth_authorized", user_id: admin.id, client_id:, channel: "oauth")
    end

    it "tells the client the admin denied it" do
      expect(query(approve("deny"))).to include("error" => "access_denied", "state" => "xyz")
      expect(events.last).to have_attributes(kind: "oauth_denied", user_id: admin.id)
    end

    it "needs a signed-in admin" do
      post "/oauth/authorize", params: {mcp_request: consent_reference, decision: "allow"}

      expect(response).to redirect_to("/login")
    end

    it "refuses an admin the host won't let approve" do
      oauth.eligible = ->(_user, request:, consented_at:) { request.nil? }
      approve

      expect(response).to have_http_status(:forbidden)
    end

    it "refuses an admin the page's own policy keeps out" do
      reference = consent_reference
      allow_any_instance_of(ReactiveAdmin::OauthConsentsController).to receive(:authorized?)
        .and_wrap_original { |original, action, subject| subject != ReactiveAdmin::Mcp::OAuth.consent_page && original.call(action, subject) }
      approve(reference:)

      expect(response.location.to_s).not_to start_with(redirect_uri)
    end

    it "refuses an expired or tampered request" do
      expect(approve(reference: "#{consent_reference}x")).to be_nil
      expect(response).to have_http_status(:bad_request)
    end

    it "refuses a cross-site submission" do
      reference = consent_reference
      sign_in admin
      post "/oauth/authorize", params: {mcp_request: reference, decision: "allow"}, headers: {"Sec-Fetch-Site" => "cross-site"}
      expect(response).to have_http_status(:forbidden)

      post "/oauth/authorize", params: {mcp_request: reference, decision: "allow"}, headers: {"Origin" => "https://evil.example"}
      expect(response).to have_http_status(:forbidden)
    end

    it "needs the CSRF token" do
      reference = consent_reference
      sign_in admin
      ActionController::Base.allow_forgery_protection = true
      post "/oauth/authorize", params: {mcp_request: reference, decision: "allow"}

      expect(response).to have_http_status(:unprocessable_content).or have_http_status(:forbidden)
    ensure
      ActionController::Base.allow_forgery_protection = false
    end
  end

  describe "the token endpoint" do
    it "exchanges a code for a 12-hour read-only token, once" do
      issued = code
      body = redeem(issued)

      expect(body).to include("token_type" => "Bearer", "expires_in" => 12.hours.to_i, "scope" => "admin:read", "access_token" => be_present)
      expect(body).not_to have_key("refresh_token")
      expect(response.headers["Cache-Control"]).to include("no-store")
      expect(events.last).to have_attributes(kind: "oauth_token", user_id: admin.id, client_id:, channel: "oauth")

      expect(redeem(issued)).to include("error" => "invalid_grant")
    end

    it "works with CSRF protection on, since public clients send no token" do
      issued = code
      ActionController::Base.allow_forgery_protection = true

      expect(redeem(issued)).to include("access_token")
    ensure
      ActionController::Base.allow_forgery_protection = false
    end

    {
      "a wrong verifier" => {code_verifier: "x" * 43},
      "another redirect_uri" => {redirect_uri: "http://127.0.0.1:1/callback"},
      "another resource" => {resource: "http://www.example.com/api/admin/posts"}
    }.each do |name, overrides|
      it "refuses #{name} without burning the code" do
        issued = code

        expect(redeem(issued, **overrides)["error"]).to be_in(%w[invalid_grant invalid_target])
        expect(redeem(issued)).to include("access_token")
      end
    end

    it "refuses an expired code, another client's code and an unknown grant" do
      issued = code

      travel(61.seconds) { expect(redeem(issued)).to include("error" => "invalid_grant") }
      expect(redeem(issued, client_id: "pinned-client")).to include("error" => "invalid_grant")
      expect(redeem(issued, client_id: "nobody")).to include("error" => "invalid_client")
      expect(response).to have_http_status(:unauthorized)
      expect(redeem(issued, grant_type: "refresh_token")).to include("error" => "unsupported_grant_type")
    end

    it "refuses a verifier that isn't a string" do
      post "/oauth/token", params: {grant_type: "authorization_code", code:, client_id:, redirect_uri:, code_verifier: 10**42, resource:}.to_json,
        headers: {"CONTENT_TYPE" => "application/json"}

      expect(response.parsed_body).to include("error" => "invalid_grant")
    end
  end

  describe "the access token" do
    it "reads through MCP, read-only, as the admin who approved" do
      token = access_token

      expect(rpc("ping", token:)["result"]).to eq({})
      expect(rpc("tools/list", token:).dig("result", "tools").pluck("name")).not_to include("update_record", "reveal_value")
      expect(call_tool("list_records", {resource: "posts"}, token:)).to include("resource" => "posts", "records" => [])
    end

    it "never authenticates on the raw admin API" do
      token = access_token

      get "/api/admin/posts", headers: {"Authorization" => "Bearer #{token}", "Accept" => "application/vnd.reactiveadmin+json"}

      expect(response).to have_http_status(:unauthorized)
    end

    it "stops working once the admin isn't eligible, the server is off, the key changes, the client is removed or it expires" do
      token = access_token

      oauth.eligible = ->(_user, request:, consented_at:) { consented_at > 1.minute.from_now }
      rpc("ping", token:)
      expect(response).to have_http_status(:unauthorized)
      oauth.eligible = ->(_user, **) { true }

      oauth.enabled = false
      rpc("ping", token:)
      expect(response).to have_http_status(:unauthorized)
      oauth.enabled = true

      oauth.key_version = "2"
      rpc("ping", token:)
      expect(response).to have_http_status(:unauthorized)
      oauth.key_version = "1"

      clients = oauth.clients
      oauth.clients = clients.except(client_id)
      rpc("ping", token:)
      expect(response).to have_http_status(:unauthorized)
      oauth.clients = clients

      travel(12.hours + 1.second) { rpc("ping", token:) }
      expect(response).to have_http_status(:unauthorized)
    end

    it "refuses to boot without its hooks or a consent page" do
      oauth.eligible = nil
      expect { ReactiveAdmin::Mcp::OAuth.validate! }.to raise_error(ArgumentError, /eligible/)
      oauth.eligible = ->(_user, **) { true }

      allow(ReactiveAdmin::Mcp::OAuth).to receive(:consent_page).and_return(nil)
      expect { ReactiveAdmin::Mcp::OAuth.validate! }.to raise_error(ArgumentError, /connections_page/)
    end

    it "draws and checks nothing for a host that doesn't configure it" do
      original = oauth.issuer
      oauth.issuer = nil
      mcp = ReactiveAdmin.config.mcp
      saved = mcp.write_scope
      mcp.write_scope = nil
      expect(ReactiveAdmin::Mcp::OAuth).not_to receive(:validate!)

      routes = ActionDispatch::Routing::RouteSet.new
      routes.draw { ReactiveAdmin.routes(self) }

      expect(routes.routes.map { it.path.spec.to_s }.grep(/oauth/)).to be_empty
      expect(mcp.resource_metadata_url).to be_nil
    ensure
      oauth.issuer = original
      mcp.write_scope = saved
    end

    it "refuses to boot with an issuer that isn't an https origin, a file cache, or a write or reveal scope its tokens would hold" do
      validate = -> { ReactiveAdmin::Mcp::OAuth.validate! }
      original = oauth.issuer
      ["https://admin.example.com#x", "https://user@admin.example.com", "https://admin.example.com/admin"].each do |issuer|
        oauth.issuer = issuer
        expect(&validate).to raise_error(ArgumentError, /origin/)
      end

      oauth.issuer = "http://admin.example.com"
      allow(Rails.env).to receive(:local?).and_return(false)
      expect(&validate).to raise_error(ArgumentError, /https/)
      oauth.issuer = "https://admin.example.com"
      allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::FileStore.new(Dir.tmpdir))
      expect(&validate).to raise_error(ArgumentError, /FileStore/)
      allow(Rails).to receive(:cache).and_call_original
      oauth.issuer = original
      allow(Rails.env).to receive(:local?).and_call_original

      mcp = ReactiveAdmin.config.mcp
      %i[write_scope reveal_scope].product([nil, " ", "admin:read", :"admin:read"]).each do |name, value|
        saved = mcp.public_send(name)
        mcp.public_send(:"#{name}=", value)
        expect(&validate).to raise_error(ArgumentError, /#{name}/)
      ensure
        mcp.public_send(:"#{name}=", saved)
      end
    end

    it "keeps codes and tokens out of the logs" do
      filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)

      expect(filter.filter("code_verifier" => "v", "mcp_request" => "r", "code" => "c"))
        .to eq("code_verifier" => "[FILTERED]", "mcp_request" => "[FILTERED]", "code" => "c")
    end
  end
end
