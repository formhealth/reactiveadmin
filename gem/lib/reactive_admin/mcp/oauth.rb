module ReactiveAdmin
  module Mcp
    # A small OAuth 2.1 authorization server for MCP clients that keeps no state: codes and access tokens
    # are encrypted, self-contained values. Public clients only, authorization code with PKCE S256, loopback
    # redirects, allowlisted client IDs (client ID metadata document URLs or pre-registered ids), and one
    # read-only scope. There is no refresh token: after ACCESS_TTL the client asks the admin again.
    #
    # Nothing can be revoked one token at a time. `eligible` runs on every MCP request, `enabled` turns
    # it all off, and a new `key_version` invalidates everything issued.
    module OAuth
      REQUEST_TTL = 10.minutes
      CODE_TTL = 60.seconds
      ACCESS_TTL = 12.hours
      # localhost too: Claude Code registers http://localhost callbacks.
      LOOPBACK = %r{\Ahttp://(?:127\.0\.0\.1|\[::1\]|localhost)(?::\d{1,5})?(?<path>/[A-Za-z0-9\-._~%/]*)?\z}
      CHALLENGE = /\A[A-Za-z0-9_-]{43}\z/
      VERIFIER = /\A[A-Za-z0-9\-._~]{43,128}\z/
      MAX_LENGTHS = {"redirect_uri" => 128, "state" => 512}.freeze
      # Not `code`: the gem masks columns matching filter_parameters, and a logged code is useless without its verifier.
      FILTERED_PARAMS = [/\Acode_verifier\z/, /\Amcp_request\z/].freeze

      # `redirectable` errors go back to the client's callback; the others are answered in place, since the
      # callback itself can't be trusted.
      class Error < StandardError
        attr_reader :code
        # The client's validated callback carrying this error, for errors raised after the callback was checked.
        attr_accessor :callback

        def initialize(code, message, redirectable: true)
          super(message)
          @code = code
          @redirectable = redirectable
        end

        def redirectable? = @redirectable
      end

      module_function

      def config = ReactiveAdmin.config.mcp.oauth

      def enabled? = config.enabled?

      def issuer = config.issuer

      def mcp_path = File.join(ReactiveAdmin.config.mount_path.to_s, ReactiveAdmin.config.namespace.to_s, "_mcp")

      def resource = "#{issuer}#{mcp_path}"

      def protected_resource_url = "#{issuer}/.well-known/oauth-protected-resource#{mcp_path}"

      def authorization_server_metadata
        {
          issuer:,
          authorization_endpoint: "#{issuer}#{config.path}/authorize",
          token_endpoint: "#{issuer}#{config.path}/token",
          response_types_supported: ["code"],
          grant_types_supported: ["authorization_code"],
          code_challenge_methods_supported: ["S256"],
          token_endpoint_auth_methods_supported: ["none"],
          scopes_supported: [scope],
          client_id_metadata_document_supported: true,
          authorization_response_iss_parameter_supported: true
        }
      end

      def protected_resource_metadata
        {resource:, authorization_servers: [issuer], scopes_supported: [scope], bearer_methods_supported: ["header"]}
      end

      def scope = ReactiveAdmin.config.mcp.read_scope

      def client_name(client_id) = client(client_id)&.fetch(:name)

      def client(client_id)
        entry = config.clients[client_id.to_s] or return
        entry.is_a?(Hash) ? entry.symbolize_keys : {name: entry.to_s}
      end

      # Raised at route drawing, so a misconfigured host fails at boot rather than on a login.
      def validate!
        uri = begin
          URI.parse(issuer.to_s)
        rescue URI::InvalidURIError
          raise ArgumentError, "mcp.oauth.issuer is not a URL"
        end
        origin = %w[http https].include?(uri.scheme) && uri.host && uri.path.empty? && !uri.query && !uri.fragment && !uri.userinfo
        raise ArgumentError, "mcp.oauth.issuer must be an origin like https://admin.example.com" unless origin
        # Codes, verifiers and tokens cross the wire at the token endpoint.
        raise ArgumentError, "mcp.oauth.issuer must use https outside development and test" unless uri.scheme == "https" || Rails.env.local?
        raise ArgumentError, "mcp.oauth.eligible is required" unless config.eligible.respond_to?(:call)
        raise ArgumentError, "mcp.oauth.find_user is required" unless config.find_user.respond_to?(:call)
        raise ArgumentError, "mcp.oauth needs mcp.read_scope" if scope.blank?
        # Its tokens hold only the read scope, which must not also grant writes or full values.
        mcp = ReactiveAdmin.config.mcp
        {write_scope: mcp.write_scope, reveal_scope: mcp.reveal_scope}.each do |name, required|
          raise ArgumentError, "mcp.oauth needs an mcp.#{name} distinct from the read scope" if required.to_s.strip.empty? || required.to_s.strip == scope.to_s.strip
        end
        raise ArgumentError, "mcp.oauth needs a page that calls ReactiveAdmin::Mcp::OAuth.connections_page" unless consent_page
        # Codes are consumed through the cache, so a null, per-process or FileStore cache (per host, non-atomic unless_exist) would let one be redeemed twice.
        if !Rails.env.local? && [ActiveSupport::Cache::NullStore, ActiveSupport::Cache::MemoryStore, ActiveSupport::Cache::FileStore].any? { Rails.cache.is_a?(it) }
          raise ArgumentError, "mcp.oauth needs a cache shared by every process (Rails.cache is #{Rails.cache.class})"
        end
      end

      # The validated authorization request, or Error.
      def authorization_request(params)
        params = params.to_h.slice(*%w[client_id redirect_uri response_type code_challenge code_challenge_method scope resource state])
        raise Error.new("invalid_request", "Every parameter must be given once.", redirectable: false) unless params.values.all?(String)

        entry = client(params["client_id"]) or raise Error.new("invalid_client", "Unknown client_id.", redirectable: false)
        redirect = LOOPBACK.match(params["redirect_uri"].to_s) if params["redirect_uri"].to_s.bytesize <= MAX_LENGTHS["redirect_uri"]
        valid_path = redirect && (entry[:redirect_path].nil? || redirect[:path] == entry[:redirect_path])
        raise Error.new("invalid_request", "redirect_uri must be a loopback http URL this client may use.", redirectable: false) unless valid_path
        raise Error.new("invalid_request", "state is too long.", redirectable: false) if params["state"].to_s.bytesize > MAX_LENGTHS["state"]

        check_grant(params)
        params.slice("client_id", "redirect_uri", "code_challenge", "state").compact
      rescue Error => e
        e.callback = callback(params["redirect_uri"], error: e.code, error_description: e.message, state: params["state"]) if e.redirectable?
        raise
      end

      def check_grant(params)
        raise Error.new("unsupported_response_type", "response_type must be code.") unless params["response_type"] == "code"
        raise Error.new("invalid_request", "PKCE with S256 is required.") unless params["code_challenge_method"] == "S256" && CHALLENGE.match?(params["code_challenge"])
        raise Error.new("invalid_scope", "The only scope is #{scope}.") unless scope_valid?(params["scope"])
        raise Error.new("invalid_target", "resource must be #{resource}.") unless resource_valid?(params["resource"])
      end

      def scope_valid?(requested) = requested.blank? || requested.to_s.split.uniq == [scope]

      def resource_valid?(requested) = requested.blank? || (requested.is_a?(String) && same_url?(requested, resource))

      def same_url?(a, b) = normalize(a) == normalize(b)

      def normalize(url)
        uri = URI.parse(url.to_s)
        port = (uri.port == uri.default_port) ? nil : uri.port
        [uri.scheme&.downcase, uri.host&.downcase, port, uri.path.to_s.chomp("/"), uri.query]
      rescue URI::InvalidURIError
        url.to_s
      end

      # Where the admin is sent to approve: the page that called `connections_page`, with the request sealed.
      def consent_url(request)
        "#{issuer}/#{ReactiveAdmin.config.namespace}/#{consent_page.underscored_resource_name}?#{{mcp_request: seal(request, :request, expires_in: REQUEST_TTL)}.to_query}"
      end

      def consent_page = Registry.pages.find { it.reactive_options[:mcp_oauth_consent] }

      def open_request(reference) = unseal(reference, :request)

      def callback(redirect_uri, params) = "#{redirect_uri}?#{params.merge(iss: issuer).compact.to_query}"

      def issue_code(request, user, consented_at: Time.current)
        seal({"jti" => SecureRandom.uuid, "sub" => user.id.to_s, "cid" => request["client_id"], "redirect_uri" => request["redirect_uri"],
              "challenge" => request["code_challenge"], "cat" => consented_at.to_i}, :code, expires_in: CODE_TTL)
      end

      # The token response for an authorization code grant, or Error. The code is consumed last, so a request
      # that fails another check can't burn a code its rightful owner is about to redeem.
      def exchange(params)
        raise Error.new("unsupported_grant_type", "Only authorization_code is supported.") unless params[:grant_type] == "authorization_code"
        raise Error.new("invalid_client", "Unknown client_id.") unless client(params[:client_id])

        code = unseal(params[:code], :code) or raise Error.new("invalid_grant", "The code is invalid or expired.")
        raise Error.new("invalid_grant", "The code was issued to another client.") unless code["cid"] == params[:client_id]
        raise Error.new("invalid_grant", "redirect_uri doesn't match the authorization request.") unless code["redirect_uri"] == params[:redirect_uri]
        raise Error.new("invalid_grant", "The code_verifier doesn't match.") unless pkce_valid?(params[:code_verifier], code["challenge"])
        raise Error.new("invalid_target", "resource must be #{resource}.") unless resource_valid?(params[:resource])

        user = active_user(code["sub"], consented_at: code["cat"]) or raise Error.new("invalid_grant", "The user may not use MCP.")
        raise Error.new("invalid_grant", "The code was already used.") unless consume(code["jti"])

        token = seal({"sub" => code["sub"], "cid" => code["cid"], "cat" => code["cat"]}, :access, expires_in: ACCESS_TTL)
        [user, {access_token: token, token_type: "Bearer", expires_in: ACCESS_TTL.to_i, scope:}]
      end

      def pkce_valid?(verifier, challenge)
        return false unless verifier.is_a?(String) && VERIFIER.match?(verifier) && challenge

        ActiveSupport::SecurityUtils.secure_compare(Base64.urlsafe_encode64(Digest::SHA256.digest(verifier), padding: false), challenge)
      end

      def consume(jti) = Rails.cache.write("reactiveadmin:mcp-oauth:code:#{jti}", 1, unless_exist: true, expires_in: CODE_TTL * 2)

      # The Auth::Bearer resolver. An OAuth token reads through MCP only: on the raw API it would skip the
      # per-resource MCP modes.
      def bearer = Auth::Bearer.new { |token, request| identify(token, request) }

      def identify(token, request)
        return unless enabled?
        return unless request.env[Api::ENV_KEY] || request.path == mcp_path

        claims = unseal(token, :access) or return
        return unless client(claims["cid"])
        user = active_user(claims["sub"], consented_at: claims["cat"]) or return
        {user:, scopes: [scope], client_id: claims["cid"]}
      end

      def active_user(id, consented_at:, request: nil)
        user = config.find_user.call(id) or return
        user if ReactiveAdmin.config.mcp.enabled_for?(user) && eligible?(user, request:, consented_at: Time.zone.at(consented_at))
      end

      def eligible?(user, request:, consented_at:) = !!config.eligible.call(user, request:, consented_at:)

      # Whether this admin may approve a client now.
      def approvable?(user, request) = !!user && ReactiveAdmin.config.mcp.enabled_for?(user) && eligible?(user, request:, consented_at: Time.current)

      def seal(payload, kind, expires_in:) = encryptor.encrypt_and_sign(payload, purpose: "reactiveadmin.mcp_oauth.#{kind}", expires_in:)

      def unseal(value, kind)
        encryptor.decrypt_and_verify(value.to_s, purpose: "reactiveadmin.mcp_oauth.#{kind}") if value.present?
      rescue ActiveSupport::MessageEncryptor::InvalidMessage, ActiveSupport::MessageVerifier::InvalidSignature
        nil
      end

      # Keyed on the issuer too, so environments sharing a secret_key_base can't accept each other's tokens.
      def encryptor
        salt = "reactiveadmin/mcp-oauth/#{issuer}/#{config.key_version}"
        @encryptors ||= {}
        @encryptors[salt] ||= ActiveSupport::MessageEncryptor.new(
          Rails.application.key_generator.generate_key(salt, ActiveSupport::MessageEncryptor.key_len),
          url_safe: true, serializer: JSON
        )
      end

      # The consent box, for a host's own register_page: the page's name, menu and policy stay the host's.
      #
      #   ActiveAdmin.register_page "MCP Access" do
      #     menu parent: "System"
      #     ReactiveAdmin::Mcp::OAuth.connections_page(self)
      #   end
      def connections_page(dsl)
        dsl.config.reactive_options[:mcp_oauth_consent] = true
        dsl.api :session_only
        dsl.reactive do
          expose true
          mcp :none
        end
        # The Authorize button mustn't be framed. The new admin's page is its shell, which carries the host's own headers.
        dsl.controller { after_action { response.headers["X-Frame-Options"] = "DENY" } }
        dsl.content(title: dsl.config.name) { OAuth::Consent.new(self).render }
      end

      autoload :Consent, "reactive_admin/mcp/oauth/consent"
    end
  end
end
