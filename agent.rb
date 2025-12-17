# frozen_string_literal: true

require "net/http"
require "json"
require "uri"
require "ruby_llm/mcp"

# ========== Ollama helper ==========
OLLAMA_URL = URI("http://localhost:11434/api/chat")

def ollama_summarize(text, model: "llama3.2:1b")
  http = Net::HTTP.new(OLLAMA_URL.host, OLLAMA_URL.port)
  req = Net::HTTP::Post.new(OLLAMA_URL)
  req["Content-Type"] = "application/json"
  req.body = {
    model: model,
    messages: [
      {
        role: "user",
        content: "ใน Banana AI Assistant มี repo และ work item อะไรบ้าง :\n\n#{text}"
      }
    ],
    stream: false
  }.to_json

  res = http.request(req)
  JSON.parse(res.body).dig("message", "content")
end

# ========== MCP client ==========
ado_mcp = RubyLLM::MCP.client(
  name: "azure-devops",
  transport_type: :stdio,
  config: {
    command: "npx",
    args: ["-y", "@azure-devops/mcp", "bananacoding"]
  }
)

# puts ado_mcp.tools.class
# puts ado_mcp.tools.map(&:name)

# ========== เรียก tool จริง ==========
puts " Calling core_list_projects ..."

tool = ado_mcp.tools.find { |t| t.name == "core_list_projects" }
raise "Tool core_list_projects not found" unless tool

result = tool.call({})

def extract_text(result)
  return "" unless result

  # ruby_llm-mcp 2 รูปแบบที่พบบ่อย
  if result.respond_to?(:content) && result.content
    return result.content.map { |c| c[:text] }.compact.join("\n")
  end

  # fallback: stringify ทั้ง object
  result.to_s
end

raw_text = extract_text(result)

puts "\n Raw MCP response:"
puts raw_text

# ========== Ollama ==========
summary = ollama_summarize(raw_text)

puts "\n Ollama:"
puts summary
