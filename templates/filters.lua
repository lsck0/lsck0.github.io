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

-- footnotes as sidenotes beside the line that cites them, inline: a small may hold no paragraphs, so a note is only
-- paragraphs, joined by line breaks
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
    '<sup class="sidenote-ref"><a href="#sidenote-' .. number .. '" id="sidenote-ref-' .. number .. '">' .. number .. "</a></sup>"
      .. '<small class="sidenote" id="sidenote-' .. number .. '" role="note"><sup>' .. number .. "</sup> " .. html .. "</small>"
  )
end

-- runs after the inlines and blocks
function Meta(meta)
  for name in pairs(needs) do
    meta[name] = true
  end
  return meta
end
