# frozen_string_literal: true

require "net/http"
require "json"
require "uri"
require "ruby_llm/mcp"

# ========= MCP Client =========
ado_mcp = RubyLLM::MCP.client(
  name: "azure-devops",
  transport_type: :stdio,
  config: {
    command: "npx",
    args: ["-y", "@azure-devops/mcp", "bananacoding"]
  }
)

# ========= AutoAgent class (วางทั้ง class ที่ผมให้ไป) =========
class AutoAgent
  def initialize(ado_mcp, ollama_url)
    @ado_mcp = ado_mcp
    @ollama_url = URI(ollama_url)
    @messages = []
  end

  def fetch_available_tools
    @ado_mcp.tools.map do |t|
      {
        "type" => "function",
        "function" => {
          "name" => t.name,
          "description" => t.description,
          "parameters" => { "type" => "object", "properties" => {} }
        }
      }
    end
  end

  def post_to_ollama(payload)
    req = Net::HTTP::Post.new(@ollama_url)
    req["Content-Type"] = "application/json"
    req.body = payload.to_json
    http = Net::HTTP.new(@ollama_url.host, @ollama_url.port)
    JSON.parse(http.request(req).body)
  end

  def call_mcp_tool(name, args)
    tool = @ado_mcp.tools.find { |t| t.name == name }
    raise "Tool #{name} not found!" unless tool

    result = tool.call(args)
    extract_text(result)
  end

  def extract_text(result)
    return "" unless result
    if result.respond_to?(:content) && result.content
      result.content.map { |c| c[:text] }.compact.join("\n")
    else
      result.to_s
    end
  end

  def run(user_prompt)
    @messages << { role: "user", content: user_prompt }
    tools = fetch_available_tools

    loop do
      payload = {
        model: "llama3.2:3b",
        messages: @messages,
        tools: tools,
        stream: false
      }

      response = post_to_ollama(payload)
      message = response["message"]
      @messages << message

      break if !message["tool_calls"] || message["tool_calls"].empty?

      message["tool_calls"].each do |tc|
        name = tc["function"]["name"]
        args = tc["function"]["arguments"] || {}

        puts "⚡ MCP CALL: #{name} #{args}"

        result = call_mcp_tool(name, args)
        puts "   -> Result: #{result.to_s[0..200]}..." # Show preview of result

        @messages << {
          role: "tool",
          name: name,
          content: result
        }
      end
    end

    puts "\n🤖 Final Answer:"
    puts @messages.last["content"]
  end
end

# ========= RUN AGENT =========
agent = AutoAgent.new(ado_mcp, "http://localhost:11434/api/chat")
agent.run("แสดง repository ทั้งหมดของ Banana Bootcamp")
