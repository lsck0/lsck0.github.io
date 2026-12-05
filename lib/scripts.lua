-- the scripts a page needs: mathjax for math, mermaid.js for diagrams, which draws a mermaid block from its text
local needs = {}

function Math()
  needs.math = true
end

function CodeBlock(block)
  if block.classes[1] == "mermaid" then
    needs.mermaid = true
    local text = block.text:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
    return pandoc.RawBlock("html", '<pre class="mermaid">' .. text .. "</pre>")
  end
end

-- runs after the blocks
function Meta(meta)
  for name in pairs(needs) do
    meta[name] = true
  end
  return meta
end
