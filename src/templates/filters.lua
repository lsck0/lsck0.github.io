-- the scripts a page needs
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

-- footnotes as sidenotes, inline, so their paragraphs are joined by line breaks
local note_count = 0

function Note(note)
  note_count = note_count + 1
  local number = tostring(note_count)
  for _, block in ipairs(note.content) do
    if block.t ~= "Para" and block.t ~= "Plain" then
      error("footnote " .. number .. " holds a " .. block.t .. ", but a sidenote takes paragraphs only")
    end
  end
  local html = pandoc.write(pandoc.Pandoc(note.content), "html5", {
    html_math_method = PANDOC_WRITER_OPTIONS.html_math_method,
  })
  html = html:gsub("^%s*<p>", ""):gsub("</p>%s*$", ""):gsub("</p>%s*<p>", "<br>")
  return pandoc.RawInline(
    "html",
    ('<sup class="sidenote-ref"><a href="#sidenote-%s" id="sidenote-ref-%s">%s</a></sup>'):format(
      number,
      number,
      number
    )
      .. ('<small class="sidenote" id="sidenote-%s" role="note"><sup>%s</sup> %s</small>'):format(number, number, html)
  )
end

-- runs after the inlines and blocks
function Meta(meta)
  for name in pairs(needs) do
    meta[name] = true
  end
  return meta
end
