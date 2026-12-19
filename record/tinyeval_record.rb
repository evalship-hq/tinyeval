# Records an AI call your app made, as one line of JSON.
#
# In an eval run, tinyeval sets TINYEVAL_CALLS to a file and the call goes there, so a failing eval shows every call
# it made. Elsewhere, with TINYEVAL_CALLS_URL set, the call is posted there in the background, with
# TINYEVAL_CALLS_KEY as a bearer token. With neither set, it does nothing.
#
# Copy this file into your app: it needs only Ruby's standard library. The fields:
# https://github.com/evalship-hq/tinyeval/blob/main/formats.md
require "json"
require "net/http"

module Tinyeval
  RECORD_USER_AGENT = "tinyeval-record/1"

  # Records the AI call named +call+, with fields such as input:, output:, context:, model:, duration_ms: or cost:.
  # Returns the thread that posts it, to join where the process may stop first, or nil.
  def self.record(call, url: nil, key: nil, **fields)
    line = { call: call }.merge(fields.compact)
    path = ENV["TINYEVAL_CALLS"]
    if path && !path.empty?
      # An eval run: its calls stay out of production's.
      File.write(path, "#{JSON.generate(line)}\n", mode: "a")
      return nil
    end
    url ||= ENV["TINYEVAL_CALLS_URL"]
    return nil if url.nil? || url.empty?
    key ||= ENV["TINYEVAL_CALLS_KEY"]
    Thread.new do
      post(url, key, line)
    rescue StandardError => e # never in the app's way
      warn "tinyeval: couldn't send the call #{call}: #{e.message}"
    end
  end

  # Posts +body+ as JSON and returns the reply. Raises on a network error or an error status, with its body.
  def self.post(url, key, body, timeout: 5)
    uri = URI(url)
    request = Net::HTTP::Post.new(uri, "Content-Type" => "application/json", "User-Agent" => RECORD_USER_AGENT)
    request["Authorization"] = "Bearer #{key}" if key && !key.empty?
    request.body = JSON.generate(body)
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https",
                                                   open_timeout: timeout, read_timeout: timeout, write_timeout: timeout) do |http|
      http.request(request)
    end
    raise "#{response.code}: #{response.body.to_s[0, 500]}" unless response.is_a?(Net::HTTPSuccess)

    response.body.to_s
  end
end
