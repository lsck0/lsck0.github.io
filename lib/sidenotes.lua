-- footnotes as sidenotes beside the line that cites them, inline: a small may hold no paragraphs, so a note is only
-- paragraphs, joined by line breaks
local count = 0

function Note(note)
  count = count + 1
  for _, block in ipairs(note.content) do
    if block.t ~= "Para" and block.t ~= "Plain" then
      error("footnote " .. count .. " holds a " .. block.t .. ", but a sidenote takes paragraphs only")
    end
  end
  local html = pandoc.write(pandoc.Pandoc(note.content), "html5", {
    html_math_method = PANDOC_WRITER_OPTIONS.html_math_method,
  })
  html = html:gsub("^%s*<p>", ""):gsub("</p>%s*$", ""):gsub("</p>%s*<p>", "<br>")
  return pandoc.RawInline(
    "html",
    string.format(
      '<sup class="sidenote-ref"><a href="#sidenote-%d" id="sidenote-ref-%d">%d</a></sup>'
        .. '<small class="sidenote" id="sidenote-%d" role="note"><sup>%d</sup> %s</small>',
      count,
      count,
      count,
      count,
      count,
      html
    )
  )
end
