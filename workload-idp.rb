#!/usr/bin/env ruby
#
# Workload Identity Provider Mock Implementation
#


#--------------------------------------------------
# Libraries
#--------------------------------------------------

require 'json'
require 'json/jwt'
require 'logger'
require 'securerandom'
require 'sinatra'
require 'time'
require 'uri'


#--------------------------------------------------
# Extension
#--------------------------------------------------

class Hash
  def to_pretty_json
    JSON.pretty_generate(self) + "\n"
  end
end


module URI
  class Generic
    def origin
      # Both "scheme" and "host" are required to construct the origin.
      return nil unless scheme && host

      # ":{port}" if the "port" is not the default port.
      port_part = (port == default_port) ? "" : ":#{port}"

      # Construct the origin.
      "#{scheme}://#{host}#{port_part}"
    end
  end
end


module JSON
  class JWK
    def to_public
      h = {}
      h[:kty] = self[:kty]
      h[:alg] = self[:alg] if self[:alg]
      h[:kid] = self[:kid] if self[:kid]

      case
      when rsa?
        h[:n] = self[:n]
        h[:e] = self[:e]
      when ec?
        h[:crv] = self[:crv]
        h[:x]   = self[:x]
        h[:y]   = self[:y]
      when oct?
        h[:k] = self[:k]
      end

      h
    end
  end
end


#--------------------------------------------------
# Web Server Configuration Implementation
#--------------------------------------------------

# Build configuration for this Workload Identity Provider
def build_configuration()
  # The name of the file containing a private key in JWK format
  # for signing assertions. The environment variable
  # 'WORKLOAD_IDP_ASSERTION_SIGNING_KEY_FILE' can overwrite the
  # default value.
  assertion_signing_key_file =
    env_string(
      'WORKLOAD_IDP_ASSERTION_SIGNING_KEY_FILE',
      '/run/secrets/assertion-signing-key.jwk')

  # Read the private key file.
  assertion_signing_key_json =
    File.read(assertion_signing_key_file)

  # Parse the content of the private key file.
  assertion_signing_key_dict =
    JSON.parse(assertion_signing_key_json, {symbolize_names: true})

  # Construct a JWK instance from the private key.
  assertion_signing_jwk =
    JSON::JWK.new(assertion_signing_key_dict)

  # Construct a JWK instance representing the public key
  # that is paired with the private key.
  assertion_verification_jwk = assertion_signing_jwk.to_public

  # Determine the issuer identifier of this Workload Identity Provider.
  # The environment variable 'WORKLOAD_IDP_IDENTIFIER' can overwrite the
  # default value.
  identifier =
    env_string(
      'WORKLOAD_IDP_IDENTIFIER',
      'http://host.docker.internal:10080')

  # Determine the port number on which this Workload Identity Provider runs.
  # The environment variable 'WORKLOAD_IDP_PORT' can overwrite the default value.
  port = env_integer('WORKLOAD_IDP_PORT', 10080)

  # The path component of the issuer identifier.
  path = URI.parse(identifier).path

  # The URL at which the JWK Set Document is published.
  jwks_uri = URI.parse(identifier).origin + '/jwks'

  # The default assertion duration in seconds. The environment variable
  # 'WORKLOAD_IDP_DEFAULT_ASSERTION_DURATION' can overwrite the default value.
  assertion_duration =
    env_integer('WORKLOAD_IDP_DEFAULT_ASSERTION_DURATION', 3600)

  # The default authorization server. The environment variable
  # 'WORKLOAD_IDP_DEFAULT_AUTHORIZATION_SERVER' can overwrite the default value.
  authorization_server =
    env_string(
      'WORKLOAD_IDP_DEFAULT_AUTHORIZATION_SERVER',
      'https://trial.authlete.net')

  # The default agent. The environment variable 'WORKLOAD_IDP_DEFAULT_AGENT'
  # can set the default value. If the default value is not set, the agent
  # name (the value of the "sub" claim) is randomly generated at runtime.
  agent = env_string('WORKLOAD_IDP_DEFAULT_AGENT')

  {
    identifier:                 identifier,
    port:                       port,
    path:                       path,
    jwks_uri:                   jwks_uri,
    assertion_signing_jwk:      assertion_signing_jwk,
    assertion_verification_jwk: assertion_verification_jwk,
    defaults: {
      assertion_duration:       assertion_duration,
      authorization_server:     authorization_server,
      agent:                    agent
    }
  }
end


# Interpret the value of the specified environment variable as a non-empty
# string, or use the specified default value if the variable is missing or
# empty.
def env_string(variable_name, default_value = nil)
  val = ENV[variable_name]
  (val && !val.empty?) ? val : default_value
end


# Interpret the value of the specified environment variable as an integer,
# or use the specified default value if the interpretation failed.
def env_integer(variable_name, default_value)
  Integer(ENV[variable_name], exception: false) || default_value
end


#--------------------------------------------------
# Web Server Configuration
#--------------------------------------------------

configure do
  # The configuration of this Workload Identity Provider
  $configuration = build_configuration()

  set :bind, '0.0.0.0'
  set :port, $configuration[:port]
  set :host_authorization, { permitted_hosts: [] }
  set :logger, Logger.new($stdout)

  mime_type :oauth_wag_jwt, 'application/oauth-wag+jwt'

  settings.logger.info "Mock Workload Identity Provider"
  settings.logger.info "  identifier = #{$configuration[:identifier]}"
  settings.logger.info "  jwks_uri   = #{$configuration[:jwks_uri]}"
end


#--------------------------------------------------
# Endpoints
#--------------------------------------------------

# Metadata Endpoint
get "/.well-known/workload-identity-provider#{$configuration[:path]}" do
  metadata_endpoint
end

# Metadata Endpoint (for old drafts of the WAG specification)
get "/.well-known/oauth-authorization-server#{$configuration[:path]}" do
  metadata_endpoint
end

# Metadata Endpoint (for old drafts of the WAG specification)
get "#{$configuration[:path]}/.well-known/openid-configuration" do
  metadata_endpoint
end


# JWK Set Document Endpoint
get '/jwks' do
  content_type :json
  {
    keys: [
      $configuration[:assertion_verification_jwk]
    ]
  }.to_pretty_json
end


# Assertion Endpoint (GET)
get '/assertion' do
  assertion_endpoint
end


# Assertion Endpoint (POST)
post '/assertion' do
  # The request body (JSON) is used as the base for
  # the payload of the assertion.
  assertion_endpoint
end


#--------------------------------------------------
# Endpoints Implementation
#--------------------------------------------------

helpers do
  # The implementation of the metadata endpoint
  def metadata_endpoint
    content_type :json
    {
      issuer:   $configuration[:identifier],
      jwks_uri: $configuration[:jwks_uri]
    }.to_pretty_json
  end

  # The implementation of the assertion endpoint
  def assertion_endpoint
    # Parse the request body as JSON if the request method is POST.
    # The parse_body_as_json method rewinds the body before parsing it.
    body = request.post? ? parse_body_as_json(request) : {}

    # Parse the query string.
    qparams = parse_query_parameters(request)

    # Prepare the payload of the assertion. The request body is
    # used as the base.
    payload = prepare_assertion_payload(body, qparams)

    # Prepare an assertion.
    assertion     = JSON::JWT.new(payload)
    assertion.typ = 'oauth-wag+jwt'
    assertion.kid = $configuration[:assertion_verification_jwk][:kid]
    assertion     = sign_assertion(assertion)

    # Serialize the assertion and return it as the response body.
    content_type :oauth_wag_jwt
    assertion.to_s + "\n"
  end
end


def parse_body_as_json(req)
  # Parse the request body as JSON.
  req.body.rewind
  raw = req.body.read
  raw.empty? ? {} : JSON.parse(raw, {symbolize_names: true})
rescue JSON::ParserError => e
  content_type :json
  halt 400, {
    error: 'invalid_request',
    error_description: "Failed to parse the request body as JSON: #{e.message}"
  }.to_pretty_json
end


def parse_query_parameters(req)
  # Parse the query string as Hash.
  Rack::Utils.parse_nested_query(req.query_string).transform_keys(&:to_sym)
end


def prepare_assertion_payload(body, qparams)
  payload = {}

  # iss (Issuer) - The identifier of this Workload Identity Provider
  payload[:iss] = body[:iss] || qparams[:iss] ||
                  $configuration[:identifier]

  # sub (Subject) - The Agent identifier
  payload[:sub] = body[:sub] || qparams[:sub] ||
                  $configuration[:defaults][:agent] ||
                  "agent:" + SecureRandom.alphanumeric(8)

  # aud (Audience) - The identifier of the target Authorization Server
  payload[:aud] = body[:aud] || qparams[:aud] ||
                  $configuration[:defaults][:authorization_server]

  # iat (Issuance Time)
  payload[:iat] = body[:iat] || qparams[:iat]&.to_i ||
                  Time.now.to_i

  # assertion duration
  duration = body[:duration]&.to_i || qparams[:duration]&.to_i ||
             $configuration[:defaults][:assertion_duration]

  # exp (Expiration Time)
  payload[:exp] = body[:exp] || qparams[:exp]&.to_i ||
                  payload[:iat].to_i + duration

  # jti (JWT ID)
  payload[:jti] = body[:jti] || qparams[:jti] ||
                  SecureRandom.alphanumeric(16)

  # scope (OPTIONAL)
  scope = body[:scope] || qparams[:scope]
  payload[:scope] = scope if scope

  # nickname (OPTIONAL)
  nickname = body[:nickname] || qparams[:nickname]
  payload[:nickname] = nickname if nickname

  # roles (OPTIONAL)
  roles = body[:roles] || qparams[:roles]&.split
  payload[:roles] = roles if roles

  # groups (OPTIONAL)
  groups = body[:groups] || qparams[:groups]&.split
  payload[:groups] = groups if groups

  # entitlements (OPTIONAL)
  entitlements = body[:entitlements] || qparams[:entitlements]&.split
  payload[:entitlements] = entitlements if entitlements

  # Known claims
  known_claims = [
    :iss, :sub, :aud, :iat, :exp, :jti, :scope, :nickname,
    :duration, :roles, :groups, :entitlements
  ]

  # Add all unknown claims from the body to the payload.
  payload.merge!(body.except(*known_claims))

  payload
end


def sign_assertion(assertion)
  assertion.sign(
    $configuration[:assertion_signing_jwk],
    $configuration[:assertion_signing_jwk][:alg])
end
