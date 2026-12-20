# syntax=docker/dockerfile:1

# Ruby
# https://hub.docker.com/_/ruby
FROM ruby:4.0.10

# sinatra
# https://rubygems.org/gems/sinatra
#
# rackup
# https://rubygems.org/gems/rackup
#
# puma
# https://rubygems.org/gems/puma
#
# json-jwt
# https://rubygems.org/gems/json-jwt
RUN gem install --no-document\
 sinatra:4.2.2\
 rackup:2.3.1\
 puma:8.2\
 json-jwt:1.17.2

# Workload Identity Provider implementation
COPY workload-idp.rb /

# Invoke
ENTRYPOINT ["ruby", "/workload-idp.rb"]
