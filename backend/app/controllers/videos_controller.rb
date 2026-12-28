# frozen_string_literal: true

# send_file は Range に応じないため、Rack::Files で配信する
class VideosController < ApplicationController
  before_action :authenticate_api_v1_user!

  def show
    env = request.env.merge('PATH_INFO' => request.path_info.delete_prefix('/videos'))
    write_response(*Rack::Files.new(VideoDirectory.root.to_s).call(env))
  end

  private

  def write_response(status, headers, body)
    self.status = status
    # x-cascade: pass を残すと router が次の route に進み、416 が 404 になる
    headers.except('x-cascade').each { |name, value| response.headers[name] = value }
    self.response_body = body
  end
end
