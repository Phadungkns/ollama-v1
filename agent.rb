# frozen_string_literal: true

require "net/http"
require "json"
require "uri"
require "ruby_llm/mcp"

# ========= Ollama Helper =========
OLLAMA_URL = URI("http://localhost:11434/api/chat")

def ask_ollama(prompt, model: "llama3.2:3b")
  http = Net::HTTP.new(OLLAMA_URL.host, OLLAMA_URL.port)
  req = Net::HTTP::Post.new(OLLAMA_URL)
  req["Content-Type"] = "application/json"
  req.body = {
    model: model,
    messages: [
      { role: "user", content: prompt }
    ],
    stream: false
  }.to_json

  res = http.request(req)
  JSON.parse(res.body).dig("message", "content")
end

# ========= MCP Client =========
ado_mcp = RubyLLM::MCP.client(
  name: "azure-devops",
  transport_type: :stdio,
  config: {
    command: "npx",
    args: ["-y", "@azure-devops/mcp", "bananacoding"]
  }
)

# ========= helper: extract text =========
def extract_text(result)
  return "" unless result
  if result.respond_to?(:content) && result.content
    return result.content.map { |c| c[:text] }.compact.join("\n")
  end
  result.to_s
end

# ========= helper: call tool by name =========
def call_tool(ado_mcp, tool_name, args = {})
  tool = ado_mcp.tools.find { |t| t.name == tool_name }
  raise "Tool #{tool_name} not found!" unless tool

  extract_text(tool.call(args))
end

# ========= Step 1: List available tools =========
tool_names = ado_mcp.tools.map(&:name)

# ========= Step 2: User request (ลองแก้ตรงนี้) =========
user_request = "ช่วยดึง Work Item ทั้งหมดของ project Banana Bootcamp"

# ========= Step 3: Ask LLM เพื่อเลือก Tool =========
choose_tool_prompt = <<~PROMPT
คุณคือระบบเลือก Azure DevOps Tool อัตโนมัติ

Tool ที่มีให้ใช้:
#{tool_names.join("\n")}

คำสั่งของผู้ใช้:
"#{user_request}"

ให้ตอบกลับ **เฉพาะ JSON เท่านั้น**:
ตัวอย่าง:
{"tool": "git_list_repositories", "args": {"project": "name"}}

PROMPT

puts "\n=== LLM selecting tool ==="
llm_decision = ask_ollama(choose_tool_prompt)

# ทำให้ readable
puts llm_decision

decision_json = JSON.parse(llm_decision)
selected_tool = decision_json["tool"]
selected_args = decision_json["args"] || {}

puts "\n>>> LLM Selected Tool: #{selected_tool}"
puts ">>> With Args: #{selected_args}"

# ========= Step 4: Call MCP Tool =========
raw_result = call_tool(ado_mcp, selected_tool, selected_args)

puts "\n=== Raw MCP Result ==="
puts raw_result

# ========= Step 5: Summarize With Ollama =========
summary_prompt = <<~SUMMARY
คุณคือผู้ช่วย Azure DevOps

โปรดสรุปข้อมูลนี้ให้อ่านง่ายแบบ bullet:
เน้น:
- work items / repositories / pipelines (ตามประเภท)
- ชื่อ
- id
- URL
- ค่าสำคัญอื่น ๆ

ข้อมูลดิบ:
#{raw_result}
SUMMARY

summary = ask_ollama(summary_prompt)

puts "\n=== Final Summary ==="
puts summary
