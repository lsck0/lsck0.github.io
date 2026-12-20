#!/usr/bin/env nu

const ROOT      = path self .
const CONTENT   = $ROOT | path join content
const ASSETS    = $ROOT | path join assets
const TEMPLATES = $ROOT | path join templates
const CV        = $CONTENT | path join cv main.tex
const POSTS     = $CONTENT | path join posts
const KEY       = $CONTENT | path join key.asc
const LOGO      = $ASSETS | path join logo.svg
const FONTS     = $ASSETS | path join fonts
const FONT      = $FONTS | path join kodemono.ttf
const WORK      = $ROOT | path join build
const VENDOR    = $WORK | path join vendor
const DIST      = $ROOT | path join dist

const TOOLS     = [git gpg latexmk lwarpmk pandoc pdflatex pdftotext rsvg-convert tar woff2_compress]

# the landing page's tabs in nav order
const TABS      = [home about publications projects blog imprint privacy]
# the cv's sections that get a tab of their own; about shows the rest
const CV_TABS   = { publications: ["Research Grants and Stipends" "Publications"], projects: [Projects] }
# the scripts the site serves itself rather than from a cdn: an npm package checked against its sha256, and what of
# it is served, from its directory root
const PACKAGES  = [
    {
        name: mathjax
        version: "3.2.2"
        sha256: "1b9c0a1c44df864e915690558e72adb9cc5203360daefd385084ced3b6c64c09"
        root: es5
        files: [tex-chtml.js a11y adaptors input output sre ui]
    }
    {
        name: mermaid
        version: "11.17.2"
        sha256: "6ad2f42c3fc26bbf9e45cbb6d11898972573ea52b33a5f4ff51952899f950ffd"
        root: dist
        files: [mermaid.min.js]
    }
]

def main [] {
    build
}

# serves the site and builds it again on every change to its sources; a failed build prints its error
def "main serve" [--port: int = 8765] {
    if (which python3 | is-empty) { error make { msg: "missing tools: python3" } }
    build
    job spawn { ^python3 -m http.server --bind 127.0.0.1 -d $DIST $port }
    print $"serving on http://localhost:($port)"
    for event in (watch $ROOT) {
        if ([$WORK $DIST ($ROOT | path join .git)] | any {|skip| $event.path starts-with $skip }) { continue }
        # in a fresh nu, so a change to this script counts too
        try { ^$nu.current-exe ($ROOT | path join build.nu) } catch { print "build failed" }
    }
}

def build [] {
    let missing = $TOOLS | where {|tool| (which $tool | is-empty) }
    if ($missing | is-not-empty) { error make { msg: $"missing tools: ($missing | str join ', ')" } }

    # pdftex and the footer take their time from the last commit, so the same sources build the same site
    let epoch = source-get-epoch
    $env.SOURCE_DATE_EPOCH = $epoch
    $env.FORCE_SOURCE_DATE = "1"
    let built = ($epoch | into int) * 1_000_000_000 | into datetime | date to-timezone UTC

    rm -rf $DIST
    mkdir $DIST $WORK
    # the work of earlier builds, but the downloads, so a removed post or section leaves nothing behind
    ls $WORK | where name != $VENDOR | each {|entry| rm -rf $entry.name }
    ls $ASSETS | where name != $LOGO | each {|file| cp -r $file.name $DIST }
    # the font as truetype for the banners, as woff2 for the browser
    rm ($DIST | path join fonts ($FONT | path basename))
    let font = $WORK | path join ($FONT | path basename)
    cp $FONT $font
    ^woff2_compress $font | complete | run-check $"woff2_compress for ($FONT)"
    mv ($font | path parse | update extension woff2 | path join) ($DIST | path join fonts)
    cp $KEY $DIST
    $PACKAGES | each {|package| vendor-get $package }

    let site = cv-read-identity | merge (open ($CONTENT | path join site.toml)) | insert palette (palette-from-stylesheet)
    let palette = $site.palette
    let logo = open --raw $LOGO
    $logo | str replace --all currentColor $palette.dark.fg | save -f ($DIST | path join logo-white.svg)
    $logo | str replace --all currentColor $palette.light.fg | save -f ($DIST | path join logo-dark.svg)
    # for link previews and home screens, which take no svg; with a margin, as previews crop to the edge
    let card = $WORK | path join card.svg
    $logo | str replace --all currentColor $palette.dark.fg | str replace 'viewBox="8 8 84 84"' 'viewBox="-6 -6 112 112"'
        | save -f $card
    ^rsvg-convert --width 512 --height 512 --background-color $palette.dark.bg --output ($DIST | path join logo.png) $card
    # for crawlers and clients that skip the svg links or look only at /favicon.ico: one 48px png in an ico wrapper
    let icon = $WORK | path join favicon.png
    ^rsvg-convert --width 48 --height 48 --background-color $palette.dark.bg --output $icon ($DIST | path join logo-white.svg)
    let png = open --raw $icon | into binary
    let size = $png | bytes length | into binary | bytes at 0..3
    bytes build 0x[00 00 01 00 01 00 30 30 00 00 01 00 20 00] $size 0x[16 00 00 00] $png | save -f ($DIST | path join favicon.ico)

    let cv_pdf = $"($site.title | str lowercase | str replace --all ' ' '_')_cv.pdf"
    print "cv"
    let pretex = $"\\def\\cvfingerprint{($site.fingerprint)}"
    cv-render-pdf $cv_pdf $pretex ($DIST | path join logo-dark.svg)
    let cv = lwarp-render-fragment $CV ($WORK | path join cv-html) --pretex $pretex | get body | cv-split-sections
    let cv_html = {|titles| $titles | each {|title| $cv | get $title } | str join "\n" }
    let about = $cv | columns | where {|title| $title not-in ($CV_TABS | values | flatten) }
    let cv_tabs = $CV_TABS | transpose id titles | each {|tab| { id: $tab.id, html: (do $cv_html $tab.titles), pdf: false } }
        | prepend { id: about, html: (do $cv_html $about), pdf: true }

    let posts = if ($POSTS | path exists) { ls $POSTS } else { [] } | where type == dir | get name
        | each {|dir| post-render $dir $site } | sort-by date --reverse
    # backslashes before punctuation, so pandoc's markdown reader takes the summary as it is
    let posts_markdown = $posts | update summary { str replace --all --regex '([!-/:-@\[-`{-~])' '\$1' }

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
    let home = {
        meta: {
            title: $site.title
            tagline: $site.tagline
            fingerprint: $site.fingerprint
            links: $site.links
            currently: ($site.currently? | default [])
        }
        vars: {
            handle: $site.handle
            key: (open --raw $KEY | str trim)
            # inline, so it takes the text colour of either scheme
            logo: ($logo | str replace ' width="512" height="512"' ' class="logo" aria-hidden="true"')
        }
    }
    let tabs = $TABS | each {|id|
        let html = match $id {
            home => ("" | template-render home.html $home.meta $home.vars)
            blog => ("" | template-render blog.html { posts: $posts_markdown } {})
            imprint | privacy => (open --raw ($CONTENT | path join $"($id).md") | template-render body.html {} {})
            _ => {
                let tab = $cv_tabs | where id == $id | get 0?
                if $tab == null { error make { msg: $"no source for the tab ($id)" } }
                "" | template-render cv.html {} { html: $tab.html, pdf: $tab.pdf, cv-pdf: $cv_pdf }
            }
        }
        { id: $id, html: $html }
    }
    let vars = {
        sections: $tabs
        math: ($cv_tabs.html | any {|html| $html =~ '\\[(\[]' })
        built: ($built | format date "%Y-%m-%dT%H:%M:%SZ")
        built-text: ($built | format date "%Y-%m-%d %H:%M UTC")
        ...(page-get-head $site "" "profile" $site.title $site.description { "@type": "ProfilePage", mainEntity: $person })
    }
    "" | template-render index.html { title: $site.title } $vars | save -f ($DIST | path join index.html)

    let updated = $posts.date | first | default ($built | format date "%Y-%m-%d")
    let pages = $posts | each {|post| { path: $"blog/($post.slug)/", date: $post.changed } }
        | prepend { path: "", date: ($built | format date "%Y-%m-%d") }
    let feed = { url: $site.url, title: $site.title, updated: $updated, posts: $posts, pages: $pages }
    # plain text, escaped here: pandoc would turn markdown in a title into html
    let rss = {
        url: $site.url
        title: ($site.title | html-encode)
        description: ($site.description | html-encode)
        updated: ($updated | date-to-rfc822)
        posts: ($posts | each {|post|
            { slug: $post.slug, title: ($post.title | html-encode), summary: ($post.summary | html-encode), pubdate: ($post.date | date-to-rfc822) }
        })
    }
    "" | template-render rss.xml {} $rss | save -f ($DIST | path join rss.xml)
    "" | template-render sitemap.xml $feed {} | save -f ($DIST | path join sitemap.xml)
    let llms = $feed | merge {
        handle: $site.handle
        cv-pdf: $cv_pdf
        description: $site.description
        tagline: $site.tagline
        profiles: $profiles
        posts: $posts_markdown
    }
    "" | template-render llms.txt $llms {} --to plain | save -f ($DIST | path join llms.txt)
    $"User-agent: *\nAllow: /\nSitemap: ($site.url)/sitemap.xml\n" | save -f ($DIST | path join robots.txt)

    print $"built ($DIST)"
}

# ---- sources ----------------------------------------------------------------

# the time of the last commit, in seconds since the epoch
def source-get-epoch []: nothing -> string {
    ^git -C $ROOT log -1 --format=%ct | complete | run-check "git log for the build's time" | str trim
}

# when a path last changed in a commit, as YYYY-MM-DD; nothing before its first commit
def source-get-changed [path: path]: nothing -> string {
    ^git -C $ROOT log -1 --format=%cs -- $path | complete | run-check $"git log for ($path)" | str trim
}

# who the site is about, from the cv's \cv... macros and the key's fingerprint
def cv-read-identity []: nothing -> record {
    let source = open --raw $CV
    let cv = [name tagline domain jobtitle employer university github orcid email] | each {|name|
        let value = $source | parse --regex $"\\\\newcommand\\{\\\\cv($name)\\}\\{\(?<value>[^}]*\)\\}" | get value.0?
        if $value == null { error make { msg: $"($CV) defines no \\cv($name)" } }
        { $name: $value }
    } | into record
    {
        title: $cv.name
        tagline: $cv.tagline
        url: $"https://($cv.domain)"
        handle: $cv.github
        fingerprint: (key-get-fingerprint)
        job-title: $cv.jobtitle
        employer: $cv.employer
        university: $cv.university
        links: [
            { name: github, detail: $cv.github, url: $"https://github.com/($cv.github)" }
            { name: orcid, detail: $cv.orcid, url: $"https://orcid.org/($cv.orcid)" }
            { name: email, detail: $cv.email, url: $"mailto:($cv.email)" }
        ]
    }
}

# the primary key's fingerprint in groups of four, read with a keyring of the build's own
def key-get-fingerprint []: nothing -> string {
    let home = $WORK | path join gnupg
    mkdir $home
    ^chmod 700 $home
    let fingerprint = ^gpg --homedir $home --show-keys --with-colons $KEY | complete | run-check $"gpg for ($KEY)"
        | lines | where {|line| $line starts-with "fpr:" } | get 0? | default "" | split row ":" | get 9? | default ""
    if $fingerprint !~ '^[0-9A-F]{40}$' { error make { msg: $"($KEY) holds no key with a v4 fingerprint" } }
    $fingerprint | split chars | chunks 4 | each { str join } | str join " "
}

# the colours of both schemes from the stylesheet's two :root blocks, for what cannot read it: the first paint, the
# banners and the icons
def palette-from-stylesheet []: nothing -> record {
    let blocks = open --raw ($ASSETS | path join style.css) | parse --regex '(?s):root \{(?<body>[^}]*)\}' | get body
    if ($blocks | length) != 2 { error make { msg: "style.css needs two :root blocks, the dark and the light scheme" } }
    let colours = {|css|
        $css | parse --regex '--(?<name>[a-z]+): (?<value>#[0-9a-f]{6});' | each {|colour| { $colour.name: $colour.value } } | into record
    }
    { dark: (do $colours $blocks.0), light: (do $colours $blocks.1) }
}

# a package's files from npm, downloaded and checked once into the build's cache, and copied to /<name>/
def vendor-get [package: record] {
    let unpacked = $VENDOR | path join $"($package.name)-($package.version)"
    if not ($unpacked | path exists) {
        let url = $"https://registry.npmjs.org/($package.name)/-/($package.name)-($package.version).tgz"
        let archive = http get --raw $url
        let sha256 = $archive | hash sha256
        if $sha256 != $package.sha256 {
            error make { msg: $"($url) has sha256 ($sha256), not ($package.sha256)" }
        }
        let partial = $"($unpacked).part"
        rm -rf $partial
        mkdir $partial
        $archive | ^tar -xzf - -C $partial | complete | run-check $"tar for ($url)"
        mv $partial $unpacked
    }
    let out = $DIST | path join $package.name
    mkdir $out
    $package.files | each {|file| cp -r ($unpacked | path join package $package.root $file) $out }
}

def tex-get-field [source: string, field: string]: nothing -> string {
    $source | parse --regex $"\\\\($field)\\{\(?<value>[^}]*\)\\}" | get value.0? | default ""
}

# ---- latex ------------------------------------------------------------------

# lwarp's html of the cv, cut at its section headings into a record from heading to html; the ids from the titles, as
# lwarp numbers them
def cv-split-sections []: string -> record {
    $in | split row '<h2 ' | skip 1 | each {|section|
        let title = $section | parse --regex '^[^>]*>(?<title>[^<]*)</h2>' | get title.0
        let id = $"cv-($title | str lowercase | str replace --all --regex '[^a-z0-9]+' '-' | str trim --char '-')"
        { $title: ($"<h2 ($section)" | str replace --regex '^<h2 id="[^"]*"' $"<h2 id=\"($id)\"") }
    } | into record
}

def cv-render-pdf [name: string, pretex: string, logo: path] {
    let work = $WORK | path join cv-pdf
    mkdir $work
    ^rsvg-convert --format pdf --output ($work | path join logo.pdf) $logo
    with-env { TEXINPUTS: $"($work)//:($CV | path dirname)//:" } {
        do { cd $work; ^latexmk -pdf -interaction=nonstopmode -halt-on-error $"-usepretex=($pretex)" $"-outdir=($work)" $CV } | complete
    } | run-check "latexmk for the cv" --log ($work | path join main.log)
    cp ($work | path join main.pdf) ($DIST | path join $name)
}

# lwarp as in the notes: a print run writes the html source, two html runs settle references, pdftotext makes the page;
# its headings two levels up, as it gives a section an h4, and without its mathjax loader, as the site serves its own
def lwarp-render-fragment [source: path, work: path, --pretex: string = ""]: nothing -> record {
    mkdir $work
    let job = "doc"
    $"\\PassOptionsToPackage{mathjax}{lwarp}($pretex)\\input{($source)}\n" | save -f ($work | path join $"($job).tex")

    with-env { TEXINPUTS: $"($source | path dirname)//:($TEMPLATES)//:" } {
        cd $work
        for run in [$job $"($job)_html" $"($job)_html"] {
            "" | ^pdflatex -interaction=nonstopmode -halt-on-error $run | complete
                | run-check $"pdflatex ($run) for ($source)" --log ($work | path join $"($run).log")
        }
        for step in [pdftohtml limages] {
            ^lwarpmk $step | complete | run-check $"lwarpmk ($step) for ($source)"
        }
    }

    let page = open --raw ($work | path join $"($job).html")
    # lwarp's file and page anchors lead nowhere on the site
    let body = $page
        | str replace --regex '(?s)^.*?<section class="textbody">' ''
        | str replace --regex '(?s)</section>\s*</main>.*$' ''
        | str replace --all --regex '<a id="[^"]*-auto(file|page)-\d+"></a>\n?' ''
        | str replace --all $"href=\"($job).html#" 'href="#'
        | str replace --all --regex '<(/?)h4\b' '<${1}h2'
        | str replace --all --regex '<(/?)h5\b' '<${1}h3'
        | str replace --all --regex '<(/?)h6\b' '<${1}h4'
    let mathjax = $page | parse --regex '(?s)(?<scripts><script>\s*// Lwarp MathJax.*</script>)\s*</head>' | get scripts.0
        | str replace --regex '(?s)\s*<script\s+id="MathJax-script"[^>]*>\s*</script>' ''
    { body: $body, mathjax: $mathjax, images: ($work | path join $"($job)-images") }
}

# an external run's output, or the build stops with its error; a latex run names its log and the log's first errors
def run-check [what: string, --log: path]: record -> any {
    let run = $in
    if $run.exit_code != 0 {
        let detail = if $log == null { $"($run.stderr)($run.stdout)" } else {
            let errors = open --raw $log | lines | where {|line| $line starts-with "!" } | first 5 | str join "\n"
            $"see ($log)\n($errors)"
        }
        error make { msg: $"($what) failed: ($detail)" }
    }
    $run.stdout
}

# ---- pages ------------------------------------------------------------------

# a post is a directory: main.md, or main.tex through lwarp, and whatever else it holds, copied beside the page
def post-render [dir: path, site: record]: nothing -> record {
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
        let html = lwarp-render-fragment $tex ($WORK | path join posts $slug)
        if ($html.images | path exists) { cp -r $html.images $out }
        let title = tex-get-field $source title
        let date = tex-get-field $source date
        {
            title: $title
            date: $date
            description: (tex-get-field $source postdescription)
            image: (tex-get-field $source postimage)
            # the fence keeps lwarp's html from pandoc's markdown reader
            input: $"````````{=html}\n($html.body)\n````````\n"
            meta: { title: $title, date: $date }
            vars: { lwarp-mathjax: $html.mathjax, math: true }
        }
    } else {
        error make { msg: $"($dir) has neither main.md nor main.tex" }
    }
    if $post.date !~ '^\d{4}-\d{2}-\d{2}$' or ($post.date | try { into datetime; false } catch { true }) {
        error make { msg: $"($dir): date '($post.date)' is no YYYY-MM-DD date" }
    }
    if ($post.image | is-not-empty) and not ($dir | path join $post.image | path exists) {
        error make { msg: $"($dir): image ($post.image) not found" }
    }

    # without a description of its own, rendered twice: the page's first paragraph is its description
    let summary = if ($post.description | is-not-empty) {
        $post.description
    } else {
        $post.input | template-render post.html $post.meta $post.vars | html-get-summary
    }
    let url = $"($site.url)/blog/($slug)/"
    banner-render $post.title $site ($out | path join banner.png)
    let image = $"($url)($post.image | default --empty banner.png)"
    let posting = {
        "@type": "BlogPosting"
        headline: $post.title
        datePublished: $post.date
        description: $summary
        author: { "@type": "Person", name: $site.title, url: $"($site.url)/" }
        url: $url
        image: $image
    }
    let head = page-get-head $site $"blog/($slug)/" "article" $post.title $summary $posting --image $image
    $post.input | template-render post.html $post.meta { ...$post.vars, ...$head, post: true } | save -f ($out | path join index.html)
    let changed = source-get-changed $dir | default --empty $post.date
    { slug: $slug, title: $post.title, date: $post.date, changed: $changed, summary: $summary }
}

# a post's link preview, and a picture for the post to show: the logo beside the title, in the site's own font, as a
# machine may have none
def banner-render [title: string, site: record, out: path] {
    const WIDTH_CHARS = 18
    const LINES_MAX = 3
    let width = {|text| $text | str length --grapheme-clusters }
    let words = $title | split row " " | where {|word| $word | is-not-empty }
    let lines = $words | reduce --fold [] {|word, lines|
        let last = $lines | last | default ""
        if ($last | is-not-empty) and ((do $width $"($last) ($word)") <= $WIDTH_CHARS) {
            $lines | drop | append $"($last) ($word)"
        } else {
            $lines | append $word
        }
    }
    if ($lines | length) > $LINES_MAX or ($lines | any {|line| (do $width $line) > $WIDTH_CHARS }) {
        error make { msg: $"title '($title)' does not fit its banner: ($LINES_MAX) lines of ($WIDTH_CHARS) characters" }
    }

    # the last line in the accent colour, or the last word of a single line
    let count = $lines | length
    let parts = if $count > 1 {
        ($lines | drop | each {|line| { plain: $line, accent: "" } }) ++ [{ plain: "", accent: ($lines | last) }]
    } else if ($words | length) > 1 {
        [{ plain: $"($words | drop | str join ' ') ", accent: ($words | last) }]
    } else {
        [{ plain: "", accent: $title }]
    }
    # the prompt and the title centred as one block: prompt 34, gap 80, then a line every 70
    let prompt_y = 315 - (34 + 80 + 70 * ($count - 1)) // 2 + 34
    let lines = $parts | enumerate | each {|line|
        { y: ($prompt_y + 80 + 70 * $line.index), plain: ($line.item.plain | html-encode), accent: ($line.item.accent | html-encode) }
    }

    let logo = open --raw $LOGO | str replace --all currentColor $site.palette.dark.fg
        | str replace ' width="512" height="512"' ' x="90" y="155" width="320" height="320"'
    let svg = $WORK | path join $"banner-(random uuid).svg"
    let vars = { logo: $logo, handle: $site.handle, palette: $site.palette, prompt-y: $prompt_y, lines: $lines }
    "" | template-render banner.svg {} $vars | save -f $svg
    let fonts = $WORK | path join fonts.conf
    $"<fontconfig><dir>($FONTS)</dir><cachedir>($WORK | path join fontconfig)</cachedir></fontconfig>\n"
        | save -f $fonts
    let run = with-env { FONTCONFIG_FILE: $fonts } { ^rsvg-convert --output $out $svg | complete }
    rm $svg
    $run | run-check $"rsvg-convert for the banner of '($title)'"
}

# a page from a template: meta is markdown to pandoc, vars go in as they are, through a defaults file, as a command
# line caps each argument at 128 KiB
def template-render [template: string, meta: record, vars: record, --to: string = "html5"]: string -> string {
    let input = $in
    let id = random uuid
    let meta_file = $WORK | path join $"($id)-meta.json"
    let defaults_file = $WORK | path join $"($id)-defaults.json"
    $meta | to json | save -f $meta_file
    { variables: $vars } | to json | save -f $defaults_file
    let run = (
        $input | ^pandoc --from markdown-smart --to $to --mathjax --standalone --wrap=none
            --template ($TEMPLATES | path join $template) --metadata-file $meta_file --defaults $defaults_file
            --lua-filter ($TEMPLATES | path join filters.lua)
        | complete
    )
    rm $meta_file $defaults_file
    $run | run-check $"pandoc for ($template)"
}

# a post's first paragraph of its own text as plain text, cut at a word near 200 characters, for the list of posts
def html-get-summary []: string -> string {
    let text = $in
        | str replace --all --regex '(?s)<(figure|blockquote)\b.*?</\1>' ''
        | parse --regex '(?s)<article>.*?<p>(?<text>.*?)</p>' | get text.0? | default ""
        | str replace --all --regex '(?s)<sup class="sidenote-ref">.*?</small>' ''
        | str replace --all --regex '<[^>]+>' '' | str replace --all --regex '\s+' ' ' | str trim
        | html-decode
    if ($text | str length --grapheme-clusters) <= 200 { return $text }
    ($text | str substring --grapheme-clusters 0..199 | str replace --regex '\s+\S*$' '') + " ..."
}

# what every page's head takes: the nav, the first paint, and the tags for search engines and link previews,
# html-encoded as the template takes them as they are; without an image, the logo as a small card
def page-get-head [
    site: record, path: string, type: string, title: string, description: string, ld: record, --image: string
]: nothing -> record {
    let ld = { "@context": "https://schema.org", ...$ld } | to json --raw | str replace --all "<" '\u003c'
    let card = if $image == null {
        { og-image: $"($site.url)/logo.png", og-image-logo: true, twitter-card: "summary" }
    } else {
        { og-image: ($image | html-encode), og-image-alt: ($title | html-encode), twitter-card: "summary_large_image" }
    }
    # css cannot pair a tab with its link, so the rule marking the open tab's link names every pair; a post marks blog
    let nav_current = $TABS | each {|tab| $"body:has\(#($tab):target\) nav a[href=\"/#($tab)\"]" }
        | prepend 'body:not(:has(.tab:target)):has(#home) nav a[href="/#home"]'
        | append 'body.post nav a[href="/#blog"]'
    {
        ...$card
        tabs: $TABS
        nav-current: ($nav_current | str join ",")
        palette: $site.palette
        author: ($site.title | html-encode)
        handle: $site.handle
        canonical: ($"($site.url)/($path)" | html-encode)
        og-type: $type
        og-title: ($title | html-encode)
        og-description: ($description | html-encode)
        ld-json: $ld
    }
}

def html-encode []: string -> string {
    $in | str replace --all "&" "&amp;" | str replace --all "<" "&lt;" | str replace --all ">" "&gt;"
        | str replace --all '"' "&quot;" | str replace --all "'" "&#39;"
}

def html-decode []: string -> string {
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
