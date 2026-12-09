#!/usr/bin/env nu

const ROOT      = path self .
const CONTENT   = $ROOT | path join content
const ASSETS    = $ROOT | path join assets
const TEMPLATES = $ROOT | path join templates
const LIB       = $ROOT | path join lib
const CV        = $CONTENT | path join cv main.tex
const POSTS     = $CONTENT | path join posts
const WORK      = $ROOT | path join build
const DIST      = $ROOT | path join dist

const TOOLS     = [latexmk lwarpmk pandoc pdflatex pdftotext rsvg-convert]

def main [] {
    build
}

def "main serve" [--port: int = 8765] {
    build
    print $"serving on http://localhost:($port)"
    ^python3 -m http.server --bind 127.0.0.1 -d $DIST $port
}

def build [] {
    let missing = $TOOLS | where {|tool| (which $tool | is-empty) }
    if ($missing | is-not-empty) { error make { msg: $"missing tools: ($missing | str join ', ')" } }

    rm -rf $DIST
    mkdir $DIST $WORK
    ls $ASSETS | each {|file| cp -r $file.name $DIST }
    cp ($CONTENT | path join key.asc) $DIST
    # for link previews and home screens, which take no svg; with a margin, as previews crop to the edge
    let card = $WORK | path join card.svg
    open --raw ($ASSETS | path join logo-white.svg) | str replace 'viewBox="8 8 84 84"' 'viewBox="-6 -6 112 112"' | save -f $card
    ^rsvg-convert --width 512 --height 512 --background-color "#0b1a20" --output ($DIST | path join logo.png) $card
    # for crawlers and clients that skip the svg links or look only at /favicon.ico: one 48px png in an ico wrapper
    let icon = $WORK | path join favicon.png
    ^rsvg-convert --width 48 --height 48 --background-color "#0b1a20" --output $icon ($ASSETS | path join logo-white.svg)
    let png = open --raw $icon | into binary
    let size = $png | bytes length | into binary | bytes at 0..3
    bytes build 0x[00 00 01 00 01 00 30 30 00 00 01 00 20 00] $size 0x[16 00 00 00] $png | save -f ($DIST | path join favicon.ico)

    let site = cv-identity | merge (open ($CONTENT | path join site.toml))
    let cv_pdf = $"($site.title | str lowercase | str replace --all ' ' '_')_cv.pdf"

    print "cv"
    cv-pdf $cv_pdf
    let cv = lwarp-fragment $CV ($WORK | path join cv-html) | get body | cv-sections
    let cv_join = {|titles| $titles | each {|title| $cv | get $title } | str join "\n" }

    let posts = if ($POSTS | path exists) { ls $POSTS } else { [] } | where type == dir | get name
        | each {|dir| post $dir $site } | sort-by date --reverse

    let meta = {
        title: $site.title
        tagline: $site.tagline
        fingerprint: $site.fingerprint
        links: $site.links
        currently: ($site.currently? | default [])
        posts: ($posts | each {|post| $post | update summary { markdown-escape } })
        imprint: (open --raw ($CONTENT | path join imprint.md))
        privacy: (open --raw ($CONTENT | path join privacy.md))
    }
    # inline, so it takes the text colour of either scheme
    let logo = open --raw ($ASSETS | path join logo-white.svg)
        | str replace --all "#EDEAE3" "currentColor"
        | str replace ' width="512" height="512"' ' class="logo" aria-hidden="true"'
    let profiles = $site.links | where {|link| $link.url starts-with "https://" }
    let person = {
        "@type": "Person"
        name: $site.title
        alternateName: $site.handle
        url: $"($site.url)/"
        image: $"($site.url)/logo.png"
        description: $site.tagline
        jobTitle: $site.job-title
        worksFor: { "@type": "Organization", name: $site.employer }
        alumniOf: { "@type": "CollegeOrUniversity", name: $site.university }
        sameAs: $profiles.url
    }
    let publications = ["Research Grants and Stipends" "Publications"]
    let projects = ["Projects"]
    let about = do $cv_join ($cv | columns | where {|title| $title not-in ($publications ++ $projects) })
    let tabs = { about: $about, publications: (do $cv_join $publications), projects: (do $cv_join $projects) }
    let vars = {
        ...$tabs
        math: ($tabs | values | any {|html| $html =~ '\\[(\[]' })
        key: (open --raw ($CONTENT | path join key.asc) | str trim)
        cv-pdf: $cv_pdf
        logo: $logo
        built: (date now | date to-timezone UTC | format date "%Y-%m-%dT%H:%M:%SZ")
        built-text: (date now | date to-timezone UTC | format date "%Y-%m-%d %H:%M UTC")
        ...(seo $site "" "profile" $site.title $site.description { "@type": "ProfilePage", mainEntity: $person })
    }
    "" | render index.html $meta $vars | save -f ($DIST | path join index.html)

    let updated = $posts.date | first | default (date now | format date "%Y-%m-%d")
    let pages = [{ path: "", date: $updated }] ++ ($posts | each {|post| { path: $"blog/($post.slug)/", date: $post.date } })
    let feed = { url: $site.url, title: $site.title, updated: $updated, posts: $posts, pages: $pages }
    # plain text, escaped here: pandoc would turn markdown in a title into html
    let rss = {
        url: $site.url
        title: ($site.title | html-escape)
        description: ($site.description | html-escape)
        updated: ($updated | date-to-rfc822)
        posts: ($posts | each {|post|
            { slug: $post.slug, title: ($post.title | html-escape), summary: ($post.summary | html-escape), pubdate: ($post.date | date-to-rfc822) }
        })
    }
    "" | render rss.xml {} $rss | save -f ($DIST | path join rss.xml)
    "" | render sitemap.xml $feed {} | save -f ($DIST | path join sitemap.xml)
    let llms = $feed | merge {
        handle: $site.handle
        cv-pdf: $cv_pdf
        description: $site.description
        tagline: $site.tagline
        profiles: $profiles
        posts: $meta.posts
    }
    "" | render llms.txt $llms {} --to plain | save -f ($DIST | path join llms.txt)
    $"User-agent: *\nAllow: /\nSitemap: ($site.url)/sitemap.xml\n" | save -f ($DIST | path join robots.txt)

    print $"built ($DIST)"
}

# ---- latex ------------------------------------------------------------------

# who the site is about, from the cv's \cv... macros
def cv-identity []: nothing -> record {
    let source = open --raw $CV
    let field = {|name|
        let value = $source | parse --regex $"\\\\newcommand\\{\\\\cv($name)\\}\\{\(?<value>[^}]*\)\\}" | get value.0?
        if $value == null { error make { msg: $"($CV) defines no \\cv($name)" } }
        $value
    }
    let github = do $field github
    let orcid = do $field orcid
    let email = do $field email
    {
        title: (do $field name)
        tagline: (do $field tagline)
        url: $"https://(do $field domain)"
        handle: $github
        fingerprint: (do $field fingerprint)
        job-title: (do $field jobtitle)
        employer: (do $field employer)
        university: (do $field university)
        links: [
            { name: github, detail: $github, url: $"https://github.com/($github)" }
            { name: orcid, detail: $orcid, url: $"https://orcid.org/($orcid)" }
            { name: email, detail: $email, url: $"mailto:($email)" }
        ]
    }
}

# lwarp's html of the cv, cut at its section headings into a record from heading to html
def cv-sections []: string -> record {
    $in | split row '<h4 ' | skip 1 | each {|section|
        let title = $section | parse --regex '^[^>]*>(?<title>[^<]*)</h4>' | get title.0
        { $title: $"<h4 ($section)" }
    } | reduce --fold {} {|section, all| $all | merge $section }
}

def cv-pdf [name: string] {
    let work = $WORK | path join cv-pdf
    mkdir $work
    ^rsvg-convert --format pdf --output ($work | path join logo.pdf) ($ASSETS | path join logo-dark.svg)
    let run = with-env { TEXINPUTS: $"($work)//:($CV | path dirname)//:" } {
        do { cd $work; ^latexmk -pdf -interaction=nonstopmode -halt-on-error $"-outdir=($work)" $CV } | complete
    }
    if $run.exit_code != 0 { latex-fail ($work | path join main.log) }
    cp ($work | path join main.pdf) ($DIST | path join $name)
}

# lwarp as in the notes: a print run writes the html source, two html runs settle references, pdftotext makes the page
def lwarp-fragment [source: path, work: path]: nothing -> record {
    mkdir $work
    let job = "doc"
    $"\\PassOptionsToPackage{mathjax}{lwarp}\\input{($source)}\n" | save -f ($work | path join $"($job).tex")

    with-env { TEXINPUTS: $"($source | path dirname)//:($LIB)//:" } {
        cd $work
        for run in [$job $"($job)_html" $"($job)_html"] {
            if ("" | ^pdflatex -interaction=nonstopmode -halt-on-error $run | complete).exit_code != 0 {
                latex-fail ($work | path join $"($run).log")
            }
        }
        let html = ^lwarpmk pdftohtml | complete
        if $html.exit_code != 0 { error make { msg: $"lwarpmk pdftohtml failed for ($source):\n($html.stdout)" } }
        let images = ^lwarpmk limages | complete
        if $images.exit_code != 0 { error make { msg: $"lwarpmk limages failed for ($source):\n($images.stdout)" } }
    }

    let page = open --raw ($work | path join $"($job).html")
    # lwarp's file and page anchors lead nowhere on the site
    let body = $page
        | str replace --regex '(?s)^.*?<section class="textbody">' ''
        | str replace --regex '(?s)</section>\s*</main>.*$' ''
        | str replace --all --regex '<a id="[^"]*-auto(file|page)-\d+"></a>\n?' ''
        | str replace --all $"href=\"($job).html#" 'href="#'
    let mathjax = $page | parse --regex '(?s)(?<scripts><script>\s*// Lwarp MathJax.*</script>)\s*</head>' | get scripts.0
    { body: $body, mathjax: $mathjax, images: ($work | path join $"($job)-images") }
}

def latex-fail [log: path] {
    let errors = open --raw $log | lines | where {|line| $line starts-with "!" } | first 5 | str join "\n"
    error make { msg: $"latex failed, see ($log):\n($errors)" }
}

# ---- pages ------------------------------------------------------------------

# a post is a directory: main.md, or main.tex through lwarp, and whatever else it holds, copied beside the page
def post [dir: path, site: record]: nothing -> record {
    let slug = $dir | path basename
    print $"post ($slug)"
    let out = $DIST | path join blog $slug
    mkdir $out
    ls $dir | where name !~ 'main\.(md|tex)$' | each {|file| cp -r $file.name $out }

    let md = $dir | path join main.md
    let tex = $dir | path join main.tex
    let post = if ($md | path exists) {
        let source = open --raw $md
        let meta = $source | parse --regex '(?s)^---\n(?<yaml>.*?)\n---\n' | get yaml.0? | default "" | from yaml | default {}
        {
            title: ($meta.title? | default $slug)
            date: ($meta.date? | default "" | into string)
            description: ($meta.description? | default "")
            image: ($meta.image? | default "")
            input: $source
            meta: {}
            vars: {}
        }
    } else if ($tex | path exists) {
        let source = open --raw $tex
        let html = lwarp-fragment $tex ($WORK | path join posts $slug)
        if ($html.images | path exists) { cp -r $html.images $out }
        let title = tex-field $source title
        let date = tex-field $source date
        # the fence keeps lwarp's html from pandoc's markdown reader
        let input = $"````````{=html}\n($html.body)\n````````\n"
        {
            title: $title
            date: $date
            description: (tex-field $source postdescription)
            image: (tex-field $source postimage)
            input: $input
            meta: { title: $title, date: $date }
            vars: { lwarp-mathjax: $html.mathjax }
        }
    } else {
        error make { msg: $"($dir) has neither main.md nor main.tex" }
    }
    if $post.date !~ '^\d{4}-\d{2}-\d{2}$' or ($post.date | try { into datetime; false } catch { true }) {
        error make { msg: $"($dir): date '($post.date)' is no YYYY-MM-DD date" }
    }

    # without a description of its own, rendered twice: the page's first paragraph is its description
    let summary = if ($post.description | is-not-empty) {
        $post.description
    } else {
        $post.input | render post.html $post.meta $post.vars | summary
    }
    let url = $"($site.url)/blog/($slug)/"
    banner $post.title $site.handle ($out | path join banner.png)
    if ($post.image | is-not-empty) and not ($dir | path join $post.image | path exists) {
        error make { msg: $"($dir): image ($post.image) not found" }
    }
    let image = $"($url)($post.image | default --empty banner.png)"
    let author = { "@type": "Person", name: $site.title, url: $"($site.url)/" }
    let ld = {
        "@type": "BlogPosting"
        headline: $post.title
        datePublished: $post.date
        description: $summary
        author: $author
        url: $url
        image: $image
    }
    let seo = seo $site $"blog/($slug)/" "article" $post.title $summary $ld --image $image
    $post.input | render post.html $post.meta { ...$post.vars, ...$seo } | save -f ($out | path join index.html)
    { slug: $slug, title: $post.title, date: $post.date, summary: $summary }
}

# backslashes before punctuation, so pandoc's markdown reader takes the text as it is
def markdown-escape []: string -> string {
    $in | str replace --all --regex '([!-/:-@\[-`{-~])' '\$1'
}

# a post's link preview, and a picture for the post to show: the logo beside the title, in the build's own copy of
# the site's font, as a machine may have none
def banner [title: string, handle: string, out: path] {
    const WIDTH_CHARS = 18
    const LINES_MAX = 3
    let words = $title | split row " "
    let lines = $words | reduce --fold [] {|word, lines|
        let last = $lines | last | default ""
        if ($last | is-not-empty) and (($"($last) ($word)" | str length --grapheme-clusters) <= $WIDTH_CHARS) {
            $lines | drop | append $"($last) ($word)"
        } else {
            $lines | append $word
        }
    }
    if ($lines | length) > $LINES_MAX or ($lines | any {|line| ($line | str length --grapheme-clusters) > $WIDTH_CHARS }) {
        error make { msg: $"title '($title)' does not fit its banner: ($LINES_MAX) lines of ($WIDTH_CHARS) characters" }
    }

    # the last line in the accent colour, or the last word of a single line
    let count = $lines | length
    let parts = if $count > 1 {
        $lines | enumerate | each {|line| if $line.index == $count - 1 { { plain: "", accent: $line.item } } else { { plain: $line.item, accent: "" } } }
    } else if ($words | length) > 1 {
        [{ plain: $"($words | drop | str join ' ') ", accent: ($words | last) }]
    } else {
        [{ plain: "", accent: $title }]
    }
    # the prompt and the title centred as one block: prompt 34, gap 80, then a line every 70
    let prompt_y = 315 - (34 + 80 + 70 * ($count - 1)) // 2 + 34
    let lines = $parts | enumerate | each {|line|
        { y: ($prompt_y + 80 + 70 * $line.index), plain: ($line.item.plain | html-escape), accent: ($line.item.accent | html-escape) }
    }

    let logo = open --raw ($ASSETS | path join logo-white.svg)
        | str replace ' width="512" height="512"' ' x="90" y="155" width="320" height="320"'
    let svg = $WORK | path join $"banner-(random uuid).svg"
    "" | render banner.svg {} { logo: $logo, handle: $handle, prompt-y: $prompt_y, lines: $lines } | save -f $svg
    let fonts = $WORK | path join fonts.conf
    $"<fontconfig><dir>($LIB | path join fonts)</dir><cachedir>($WORK | path join fontconfig)</cachedir></fontconfig>\n"
        | save -f $fonts
    let run = with-env { FONTCONFIG_FILE: $fonts } { ^rsvg-convert --output $out $svg | complete }
    rm $svg
    if $run.exit_code != 0 { error make { msg: $"rsvg-convert failed for the banner of '($title)':\n($run.stderr)" } }
}

# a page from a template: meta is markdown to pandoc, vars go in as they are, through a defaults file, as a command
# line caps each argument at 128 KiB
def render [template: string, meta: record, vars: record, --to: string = "html5"]: string -> string {
    let input = $in
    let id = random uuid
    let meta_file = $WORK | path join $"($id)-meta.json"
    let defaults_file = $WORK | path join $"($id)-defaults.json"
    $meta | to json | save -f $meta_file
    { variables: $vars } | to json | save -f $defaults_file
    let run = (
        $input | ^pandoc --from markdown-smart --to $to --mathjax --standalone --wrap=none
            --template ($TEMPLATES | path join $template) --metadata-file $meta_file --defaults $defaults_file
            --lua-filter ($LIB | path join scripts.lua) --lua-filter ($LIB | path join sidenotes.lua)
        | complete
    )
    rm $meta_file $defaults_file
    if $run.exit_code != 0 { error make { msg: $"pandoc failed for ($template):\n($run.stderr)" } }
    $run.stdout
}

def tex-field [source: string, field: string]: nothing -> string {
    $source | parse --regex $"\\\\($field)\\{\(?<value>[^}]*\)\\}" | get value.0? | default ""
}

# a post's first paragraph of its own text as plain text, cut at a word near 200 characters, for the list of posts
def summary []: string -> string {
    let text = $in
        | str replace --all --regex '(?s)<(figure|blockquote)\b.*?</\1>' ''
        | parse --regex '(?s)<article>.*?<p>(?<text>.*?)</p>' | get text.0? | default ""
        | str replace --all --regex '(?s)<sup class="sidenote-ref">.*?</small>' ''
        | str replace --all --regex '<[^>]+>' '' | str replace --all --regex '\s+' ' ' | str trim
        | html-unescape
    if ($text | str length --grapheme-clusters) <= 200 { return $text }
    ($text | str substring --grapheme-clusters 0..199 | str replace --regex '\s+\S*$' '') + " ..."
}

# the head's tags for search engines and link previews, html-escaped: the template takes them as they are
# without an image, the logo as a small card
def seo [
    site: record, path: string, type: string, title: string, description: string, ld: record, --image: string
]: nothing -> record {
    let ld = { "@context": "https://schema.org", ...$ld } | to json --raw | str replace --all "<" '\u003c'
    let card = if $image == null {
        { og-image: $"($site.url)/logo.png", og-image-logo: true, twitter-card: "summary" }
    } else {
        { og-image: ($image | html-escape), og-image-alt: ($title | html-escape), twitter-card: "summary_large_image" }
    }
    {
        ...$card
        author: ($site.title | html-escape)
        handle: $site.handle
        canonical: ($"($site.url)/($path)" | html-escape)
        og-type: $type
        og-title: ($title | html-escape)
        og-description: ($description | html-escape)
        ld-json: $ld
    }
}

def html-escape []: string -> string {
    $in | str replace --all "&" "&amp;" | str replace --all "<" "&lt;" | str replace --all ">" "&gt;" | str replace --all '"' "&quot;"
}

def html-unescape []: string -> string {
    $in
        | str replace --all "&lt;" "<" | str replace --all "&gt;" ">" | str replace --all "&quot;" '"' | str replace --all "&#39;" "'"
        | str replace --all "&amp;" "&"
}

# rss wants english names, whatever the build's locale
def date-to-rfc822 []: string -> string {
    let date = $in | into datetime
    let day = [Mon Tue Wed Thu Fri Sat Sun] | get (($date | format date "%u" | into int) - 1)
    let month = [Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec] | get (($date | format date "%m" | into int) - 1)
    $"($day), ($date | format date '%d') ($month) ($date | format date '%Y') 00:00:00 +0000"
}
