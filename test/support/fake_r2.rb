require "socket"

# A stand-in for Cloudflare R2 on 127.0.0.1: records every request it gets,
# keeps what is uploaded and sends it back on a GET, and answers with the
# given status (`get_status` for downloads). Point R2_ENDPOINT at #endpoint.
class FakeR2
  attr_reader :requests, :objects

  def initialize(status: 200, get_status: 200)
    @status = status
    @get_status = get_status
    @requests = []
    @objects = {}
    @server = TCPServer.new("127.0.0.1", 0)
    @thread = Thread.new { serve }
  end

  def endpoint
    "http://127.0.0.1:#{@server.addr[1]}"
  end

  def env
    {
      "R2_ACCOUNT_ID" => "test-account", "R2_ACCESS_KEY_ID" => "TESTKEY",
      "R2_SECRET_ACCESS_KEY" => "test-secret", "R2_BUCKET" => "tmc-backups", "R2_ENDPOINT" => endpoint
    }
  end

  def uploads
    requests.select { |request| request[:method] == "PUT" }
  end

  def stop
    @server.close
    @thread.join(1)
  end

  private

  def serve
    loop { handle(@server.accept) }
  rescue IOError, Errno::EBADF
    nil
  end

  def handle(client)
    method, path = client.gets.to_s.split
    headers = {}
    while (line = client.gets) && line != "\r\n"
      name, value = line.split(":", 2)
      headers[name.strip.downcase] = value.to_s.strip
    end
    body = client.read(headers["content-length"].to_i)
    @requests << { method: method, path: path, headers: headers, body: body }
    if method == "GET"
      reply = @get_status == 200 ? @objects.fetch(path, "") : ""
      client.write("HTTP/1.1 #{@get_status} Fake\r\nContent-Length: #{reply.bytesize}\r\nConnection: close\r\n\r\n")
      client.write(reply)
    else
      @objects[path] = body if @status == 200
      client.write("HTTP/1.1 #{@status} Fake\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
    end
  ensure
    client.close
  end
end

module EnvHelper
  def with_env(values)
    previous = values.keys.index_with { |key| ENV[key] }
    values.each { |key, value| ENV[key] = value }
    yield
  ensure
    previous.each { |key, value| ENV[key] = value }
  end
end
