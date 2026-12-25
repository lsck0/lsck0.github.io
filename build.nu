#!/usr/bin/env nu

# ---- constants --------------------------------------------------------------

const ROOT      = path self .
const CONTENT   = $ROOT | path join content
const SOURCE    = $ROOT | path join src
const ASSETS    = $ROOT | path join assets
const TEMPLATES = $SOURCE | path join templates
const STYLE     = $SOURCE | path join style.css
const SCRIPT    = $SOURCE | path join site.js
const CV        = $CONTENT | path join cv main.tex
const POSTS     = $CONTENT | path join posts
const KEY       = $CONTENT | path join key.asc
const LOGO      = $ASSETS | path join logo.svg
const ICONS     = $ASSETS | path join icons
const FONTS     = $ASSETS | path join fonts
const FONT      = $FONTS | path join kodemono.ttf
const WORK      = $ROOT | path join build
const VENDOR    = $WORK | path join vendor
const DIST      = $ROOT | path join dist

const TOOLS_BUILD = [git gpg latexmk lwarpmk pandoc pdflatex pdftotext rsvg-convert tar woff2_compress]
const TOOLS_CHECK = [git gitleaks prettier stylua typos]

const COMMIT_PATTERN = '^(feat|fix|perf|refactor|docs|test|build|ci|chore|revert)(\([a-z0-9-]+\))?!?: [^A-Z\s].*[^.\s]$'

# the svg attributes of the logo that a render replaces
const LOGO_VIEWBOX        = 'viewBox="8 8 84 84"'
const LOGO_VIEWBOX_MARGIN = 'viewBox="-6 -6 112 112"'
const LOGO_DIMENSIONS     = ' width="512" height="512"'
const LOGO_SIZE_PX        = 512
const FAVICON_SIZE_PX     = 48

# the size link previews expect, the logo on the left, the text block centred on the right
const BANNER = {
    width: 1200
    height: 630
    logo-x: 90
    logo-size: 320
    text-x: 480
    prompt-size: 34
    prompt-gap: 80
    title-size: 58
    line-height: 70
}
const BANNER_LINE_CHARS_MAX = 18
const BANNER_LINE_COUNT_MAX = 3
const SUMMARY_CHARS_MAX     = 200

# the landing page's tabs in nav order
const TABS    = [home about publications projects blog imprint privacy]
# the cv's sections that get a tab of their own, about shows the rest
const CV_TABS = { publications: ["Research Grants and Stipends" "Publications"], projects: [Projects] }

# npm packages the site serves itself: files are what of root is served
const PACKAGES = [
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

# ---- helpers ----------------------------------------------------------------

# an external run's output, or an error with its stderr, for a latex run the first errors of its log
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

def tools-check [tools: list<string>] {
    let missing = $tools | where {|tool| (which $tool | is-empty) }
    if ($missing | is-not-empty) {
        error make { msg: $"missing tools: ($missing | str join ', '). `devenv shell` provides them all" }
    }
}

def html-encode []: string -> string {
    $in | str replace --all "&" "&amp;" | str replace --all "<" "&lt;" | str replace --all ">" "&gt;"
        | str replace --all '"' "&quot;" | str replace --all "'" "&#39;"
}

def html-decode []: string -> string {
    $in | str replace --all "&lt;" "<" | str replace --all "&gt;" ">"
        | str replace --all "&quot;" '"' | str replace --all "&#39;" "'" | str replace --all "&amp;" "&"
}

# rss wants english names, whatever the build's locale
def date-to-rfc822 []: string -> string {
    let date = $in | into datetime
    let day = [Mon Tue Wed Thu Fri Sat Sun] | get (($date | format date "%u" | into int) - 1)
    let month = [Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec] | get (($date | format date "%m" | into int) - 1)
    $"($day), ($date | format date '%d') ($month) ($date | format date '%Y') 00:00:00 +0000"
}

def tex-get-field [source: string, field: string]: nothing -> string {
    $source | parse --regex $"\\\\($field)\\{\(?<value>[^}]*\)\\}" | get value.0? | default ""
}

# ---- sources ----------------------------------------------------------------

# the time of the last commit, in seconds since the epoch
def source-get-epoch []: nothing -> string {
    ^git -C $ROOT log -1 --format=%ct | complete | run-check "git log for the build's time" | str trim
}

# when a path last changed in a commit, as YYYY-MM-DD, empty before its first commit
def source-get-changed [path: path]: nothing -> string {
    ^git -C $ROOT log -1 --format=%cs -- $path | complete | run-check $"git log for ($path)" | str trim
}

# the primary key's fingerprint in groups of four
def key-get-fingerprint []: nothing -> string {
    let home = $WORK | path join gnupg
    mkdir $home
    ^chmod 700 $home
    let fingerprint = ^gpg --homedir $home --show-keys --with-colons $KEY | complete | run-check $"gpg for ($KEY)"
        | lines | where {|line| $line starts-with "fpr:" } | get 0? | default "" | split row ":" | get 9? | default ""
    if $fingerprint !~ '^[0-9A-F]{40}$' { error make { msg: $"($KEY) holds no key with a v4 fingerprint" } }
    $fingerprint | split chars | chunks 4 | each { str join } | str join " "
}

# the colours of both schemes, for what cannot read the stylesheet: the first paint, the banners and the icons
def palette-from-stylesheet []: nothing -> record {
    let blocks = open --raw $STYLE | parse --regex '(?s):root \{(?<body>[^}]*)\}' | get body
    if ($blocks | length) != 2 { error make { msg: "style.css needs two :root blocks, the dark and the light scheme" } }
    let colours = $blocks | each { parse --regex '--(?<name>[a-z]+): (?<value>#[0-9a-f]{6});' | transpose -rd }
    { dark: $colours.0, light: $colours.1 }
}

# who the site is about, from the cv's \cv... macros, the key and site.toml
def site-get [built: datetime]: nothing -> record {
    let cv = open --raw $CV | parse --regex '\\newcommand\{\\cv(?<name>[a-z]+)\}\{(?<value>[^}]*)\}' | transpose -rd
    let profiles = [
        { name: github, detail: $cv.github, url: $"https://github.com/($cv.github)" }
        { name: orcid, detail: $cv.orcid, url: $"https://orcid.org/($cv.orcid)" }
    ]
    {
        ...(open ($CONTENT | path join site.toml))
        built: $built
        title: $cv.name
        tagline: $cv.tagline
        url: $"https://($cv.domain)"
        handle: $cv.github
        fingerprint: (key-get-fingerprint)
        job-title: $cv.jobtitle
        employer: $cv.employer
        university: $cv.university
        profiles: $profiles
        email: { name: email, detail: $cv.email, url: $"mailto:($cv.email)" }
        palette: (palette-from-stylesheet)
        cv-pdf: $"($cv.name | str lowercase | str replace --all ' ' '_')_cv.pdf"
    }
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
    let target = $DIST | path join $package.name
    mkdir $target
    $package.files | each {|file| cp -r ($unpacked | path join package $package.root $file) $target }
}

# the files every page shares: the stylesheet, script, font and key, and the logo as svgs, png and ico
def assets-render [palette: record] {
    [$STYLE $SCRIPT $KEY] | each {|file| cp $file $DIST }
    let fonts = $DIST | path join fonts
    cp -r $FONTS $fonts
    let font = $fonts | path join ($FONT | path basename)
    ^woff2_compress $font | complete | run-check $"woff2_compress for ($FONT)"
    rm $font

    let logo = open --raw $LOGO
    let logo_light = $logo | str replace --all currentColor $palette.dark.fg
    $logo_light | save ($DIST | path join logo-white.svg)
    $logo | str replace --all currentColor $palette.light.fg | save ($DIST | path join logo-dark.svg)
    # link previews and home screens take no svg and crop to the edge
    $logo_light | str replace $LOGO_VIEWBOX $LOGO_VIEWBOX_MARGIN
        | (^rsvg-convert --width $LOGO_SIZE_PX --height $LOGO_SIZE_PX --background-color $palette.dark.bg
            --output ($DIST | path join logo.png))

    # an ico header and its one directory entry around a png, for clients that look only at /favicon.ico
    let png = $logo_light
        | ^rsvg-convert --width $FAVICON_SIZE_PX --height $FAVICON_SIZE_PX --background-color $palette.dark.bg | into binary
    let side = $FAVICON_SIZE_PX | into binary | bytes at 0..0
    let size = $png | bytes length | into binary | bytes at 0..3
    bytes build 0x[00 00 01 00 01 00] $side $side 0x[00 00 01 00 20 00] $size 0x[16 00 00 00] $png
        | save ($DIST | path join favicon.ico)
}

# ---- latex ------------------------------------------------------------------

# lwarp's html of the cv as a record from section heading to html, with ids from the titles
def cv-split-sections []: string -> record {
    $in | split row '<h2 ' | skip 1 | each {|section|
        let title = $section | parse --regex '^[^>]*>(?<title>[^<]*)</h2>' | get title.0
        let id = $"cv-($title | str lowercase | str replace --all --regex '[^a-z0-9]+' '-' | str trim --char '-')"
        { $title: ($"<h2 ($section)" | str replace --regex '^<h2 id="[^"]*"' $"<h2 id=\"($id)\"") }
    } | into record
}

def cv-render-pdf [name: string, pretex: string] {
    print "cv"
    let work = $WORK | path join cv-pdf
    mkdir $work
    ^rsvg-convert --format pdf --output ($work | path join logo.pdf) ($DIST | path join logo-dark.svg)
    with-env { TEXINPUTS: $"($work)//:($CV | path dirname)//:" } {
        do {
            cd $work
            ^latexmk -pdf -interaction=nonstopmode -halt-on-error $"-usepretex=($pretex)" $"-outdir=($work)" $CV
        } | complete
    } | run-check "latexmk for the cv" --log ($work | path join main.log)
    cp ($work | path join main.pdf) ($DIST | path join $name)
}

# a latex document as an html fragment for a page, its headings two levels up and without lwarp's mathjax loader
def lwarp-render-fragment [source: path, work: path, --pretex: string = ""]: nothing -> record {
    mkdir $work
    let job = "doc"
    $"\\PassOptionsToPackage{mathjax}{lwarp}($pretex)\\input{($source)}\n" | save -f ($work | path join $"($job).tex")

    with-env { TEXINPUTS: $"($source | path dirname)//:($TEMPLATES)//:" } {
        cd $work
        # the print run writes the html source, the second html run settles its references
        for run in [$job $"($job)_html" $"($job)_html"] {
            "" | ^pdflatex -interaction=nonstopmode -halt-on-error $run | complete
                | run-check $"pdflatex ($run) for ($source)" --log ($work | path join $"($run).log")
        }
        for step in [pdftohtml limages] {
            ^lwarpmk $step | complete | run-check $"lwarpmk ($step) for ($source)"
        }
    }

    let page = open --raw ($work | path join $"($job).html")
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

# ---- pages ------------------------------------------------------------------

# a page from a template: meta is markdown to pandoc, variables go in as they are
def template-render [template: string, meta: record, variables: record, --to: string = "html5"]: string -> string {
    let input = $in
    let id = random uuid
    let meta_file = $WORK | path join $"($id)-meta.json"
    # a file, as a command line caps each argument at 128 KiB
    let defaults_file = $WORK | path join $"($id)-defaults.json"
    $meta | to json | save -f $meta_file
    { variables: $variables } | to json | save -f $defaults_file
    let run = (
        $input | ^pandoc --from markdown-smart --to $to --mathjax --standalone --wrap=none
            --template ($TEMPLATES | path join $template) --metadata-file $meta_file --defaults $defaults_file
            --lua-filter ($TEMPLATES | path join filters.lua)
        | complete
    )
    rm $meta_file $defaults_file
    $run | run-check $"pandoc for ($template)"
}

# the variables of head.html for a page of path, type, title, description, linked-data and an optional image
def page-get-head [site: record, page: record]: nothing -> record {
    let linked_data = { "@context": "https://schema.org", ...$page.linked-data } | to json --raw
        | str replace --all "<" '\u003c'
    let card = if $page.image? == null {
        { og-image: $"($site.url)/logo.png", og-image-size: $LOGO_SIZE_PX, twitter-card: "summary" }
    } else {
        {
            og-image: ($page.image | html-encode)
            og-image-alt: ($page.title | html-encode)
            twitter-card: "summary_large_image"
        }
    }
    # css cannot pair a tab with its link, so the rule marking the open tab's link names every pair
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
        canonical: ($"($site.url)/($page.path)" | html-encode)
        og-type: $page.type
        og-title: ($page.title | html-encode)
        og-description: ($page.description | html-encode)
        linked-data: $linked_data
    }
}

# a post's first paragraph of its own text as plain text, cut at a word, for the list of posts
def html-get-summary []: string -> string {
    let text = $in
        | str replace --all --regex '(?s)<(figure|blockquote)\b.*?</\1>' ''
        | parse --regex '(?s)<article>.*?<p>(?<text>.*?)</p>' | get text.0? | default ""
        | str replace --all --regex '(?s)<sup class="sidenote-ref">.*?</small>' ''
        | str replace --all --regex '<[^>]+>' '' | str replace --all --regex '\s+' ' ' | str trim
        | html-decode
    if ($text | str length --grapheme-clusters) <= $SUMMARY_CHARS_MAX { return $text }
    ($text | str substring --grapheme-clusters 0..<$SUMMARY_CHARS_MAX | str replace --regex '\s+\S*$' '') + " ..."
}

# a post's link preview, and a picture for the post to show: the logo beside the title
def banner-render [title: string, site: record, target: path] {
    let words = $title | split row " " | where {|word| $word | is-not-empty }
    let lines = $words | reduce --fold [] {|word, lines|
        let joined = [...($lines | last 1) $word] | str join " "
        if ($lines | is-not-empty) and ($joined | str length --grapheme-clusters) <= $BANNER_LINE_CHARS_MAX {
            $lines | drop | append $joined
        } else {
            $lines | append $word
        }
    }
    let width = $lines | each { str length --grapheme-clusters } | append 0 | math max
    if ($lines | length) > $BANNER_LINE_COUNT_MAX or $width > $BANNER_LINE_CHARS_MAX {
        let limit = $"($BANNER_LINE_COUNT_MAX) lines of ($BANNER_LINE_CHARS_MAX) characters"
        error make { msg: $"title '($title)' does not fit its banner: ($limit)" }
    }

    let text_height = $BANNER.prompt-size + $BANNER.prompt-gap + $BANNER.line-height * (($lines | length) - 1)
    let prompt_y = ($BANNER.height - $text_height) // 2 + $BANNER.prompt-size
    let logo_y = ($BANNER.height - $BANNER.logo-size) // 2
    let logo_dimensions = $" x=\"($BANNER.logo-x)\" y=\"($logo_y)\" width=\"($BANNER.logo-size)\" height=\"($BANNER.logo-size)\""
    let variables = {
        banner: $BANNER
        logo: (open --raw $LOGO | str replace --all currentColor $site.palette.dark.fg
            | str replace $LOGO_DIMENSIONS $logo_dimensions)
        handle: $site.handle
        palette: $site.palette
        prompt-y: $prompt_y
        lines: ($lines | enumerate | each {|line|
            { y: ($prompt_y + $BANNER.prompt-gap + $BANNER.line-height * $line.index), text: ($line.item | html-encode) }
        })
    }
    "" | template-render banner.svg {} $variables | ^rsvg-convert --output $target | complete
        | run-check $"rsvg-convert for the banner of '($title)'"
}

# a post is a directory: main.md, or main.tex through lwarp, and whatever else it holds, copied beside the page
def post-render [directory: path, site: record]: nothing -> record {
    let slug = $directory | path basename
    print $"post ($slug)"
    let target = $DIST | path join blog $slug
    mkdir $target
    ls $directory | where name !~ 'main\.(md|tex)$' | each {|file| cp -r $file.name $target }

    let markdown = $directory | path join main.md
    let latex = $directory | path join main.tex
    let source = if ($markdown | path exists) {
        let source = open --raw $markdown
        let meta = $source | parse --regex '(?s)^---\n(?<yaml>.*?)\n---\n' | get yaml.0? | default "" | from yaml | default {}
        { ...$meta, input: $source, variables: {} }
    } else if ($latex | path exists) {
        let source = open --raw $latex
        let html = lwarp-render-fragment $latex ($WORK | path join posts $slug)
        if ($html.images | path exists) { cp -r $html.images $target }
        {
            title: (tex-get-field $source title)
            date: (tex-get-field $source date)
            description: (tex-get-field $source postdescription)
            image: (tex-get-field $source postimage)
            # the fence keeps lwarp's html from pandoc's markdown reader
            input: $"````````{=html}\n($html.body)\n````````\n"
            variables: { lwarp-mathjax: $html.mathjax, math: true }
        }
    } else {
        error make { msg: $"($directory) has neither main.md nor main.tex" }
    }
    let post = { title: $slug, date: "", description: "", image: "" } | merge ($source | compact --empty)
    let meta = { title: $post.title, date: $post.date }
    if $post.date !~ '^\d{4}-\d{2}-\d{2}$' or ($post.date | try { into datetime; false } catch { true }) {
        error make { msg: $"($directory): date '($post.date)' is no YYYY-MM-DD date" }
    }
    if ($post.image | is-not-empty) and not ($directory | path join $post.image | path exists) {
        error make { msg: $"($directory): image ($post.image) not found" }
    }

    let summary = if ($post.description | is-not-empty) { $post.description } else {
        $post.input | template-render post.html $meta $source.variables | html-get-summary
    }
    let url = $"($site.url)/blog/($slug)/"
    banner-render $post.title $site ($target | path join banner.png)
    let image = $"($url)($post.image | default --empty banner.png)"
    let head = page-get-head $site {
        path: $"blog/($slug)/"
        type: "article"
        title: $post.title
        description: $summary
        image: $image
        linked-data: {
            "@type": "BlogPosting"
            headline: $post.title
            datePublished: $post.date
            description: $summary
            author: { "@type": "Person", name: $site.title, url: $"($site.url)/" }
            url: $url
            image: $image
        }
    }
    $post.input | template-render post.html $meta { ...$source.variables, ...$head, post: true }
        | save ($target | path join index.html)
    let changed = source-get-changed $directory | default --empty $post.date
    { slug: $slug, title: $post.title, date: $post.date, changed: $changed, summary: $summary }
}

# the landing page: every tab of TABS as a section
def index-render [site: record, cv: record, posts: list] {
    let tabs = $TABS | par-each --keep-order {|id|
        let html = match $id {
            home => {
                let profiles = $site.profiles | insert icon {|link|
                    open --raw ($ICONS | path join $"($link.name).svg") | str replace '<svg' '<svg class="icon" role="img"'
                }
                "" | template-render home.html $site {
                    key: (open --raw $KEY | str trim)
                    # inline, so it takes the text colour of either scheme
                    logo: (open --raw $LOGO | str replace $LOGO_DIMENSIONS ' class="logo" aria-hidden="true"')
                    links: [...$profiles $site.email]
                }
            }
            blog => {
                # backslashes before punctuation, so pandoc's markdown reader takes the summary as it is
                let posts = $posts | update summary { str replace --all --regex '([!-/:-@\[-`{-~])' '\$1' }
                "" | template-render blog.html { posts: $posts } {}
            }
            imprint | privacy => (open --raw ($CONTENT | path join $"($id).md") | template-render body.html {} {})
            _ => {
                let about = $id == about
                let sections = if $about { $cv | reject ...($CV_TABS | values | flatten) } else {
                    $cv | select ...($CV_TABS | get $id)
                }
                let html = $sections | values | str join "\n"
                "" | template-render cv.html {} { html: $html, pdf: $about, cv-pdf: $site.cv-pdf }
            }
        }
        { id: $id, html: $html }
    }
    let head = page-get-head $site {
        path: ""
        type: "profile"
        title: $site.title
        description: $site.description
        linked-data: {
            "@type": "ProfilePage"
            mainEntity: {
                "@type": "Person"
                name: $site.title
                alternateName: $site.handle
                url: $"($site.url)/"
                image: $"($site.url)/logo.png"
                description: $site.tagline
                jobTitle: $site.job-title
                worksFor: { "@type": "Organization", name: $site.employer }
                alumniOf: { "@type": "CollegeOrUniversity", name: $site.university }
                sameAs: $site.profiles.url
            }
        }
    }
    "" | template-render index.html { title: $site.title } {
        ...$head
        sections: $tabs
        math: ($cv | values | any {|html| $html =~ '\\[(\[]' })
        built: ($site.built | format date "%Y-%m-%dT%H:%M:%SZ")
        built-text: ($site.built | format date "%Y-%m-%d %H:%M UTC")
    } | save ($DIST | path join index.html)
}

# what readers and crawlers fetch: rss.xml, sitemap.xml, llms.txt and robots.txt
def feeds-render [site: record, posts: list] {
    let today = $site.built | format date "%Y-%m-%d"
    let feed = {
        ...($site | reject built)
        updated: ($posts | get 0?.date | default $today | date-to-rfc822)
        posts: $posts
        pages: ($posts | each {|post| { path: $"blog/($post.slug)/", date: $post.changed } } | prepend { path: "", date: $today })
    }
    let rss = $feed | update title { html-encode } | update description { html-encode } | update posts {
        update title { html-encode } | update summary { html-encode } | insert pubdate {|post| $post.date | date-to-rfc822 }
    }
    "" | template-render rss.xml {} $rss | save ($DIST | path join rss.xml)
    "" | template-render sitemap.xml {} $feed | save ($DIST | path join sitemap.xml)
    "" | template-render llms.txt {} $feed --to plain | save ($DIST | path join llms.txt)
    $"User-agent: *\nAllow: /\nSitemap: ($site.url)/sitemap.xml\n" | save ($DIST | path join robots.txt)
}

# every link and source inside the site leads to a file, and every fragment to an id
def links-check [] {
    let dead = glob ($DIST | path join "{index.html,blog/**/index.html}") | each {|page|
        open --raw $page | parse --regex '\s(?:href|src)="(?<link>[^"]*)"' | get link | uniq
            | where {|link| $link !~ '^[a-z]+:' }
            | where {|link|
                let parts = $link | split row "#"
                let path = $parts.0 | str replace --regex '/$' '/index.html'
                let file = if ($path | is-empty) { $page } else if ($path starts-with "/") { $"($DIST)($path)" } else {
                    $page | path dirname | path join $path
                }
                let fragment = $parts.1? | default ""
                not ($file | path exists) or (
                    ($fragment | is-not-empty) and not (open --raw $file | str contains $"id=\"($fragment)\"")
                )
            }
            | each {|link| $"($page | path relative-to $DIST): ($link)" }
    } | flatten
    if ($dead | is-not-empty) { error make { msg: $"dead links:\n($dead | str join "\n")" } }
}

# ---- commands ---------------------------------------------------------------

# Build, preview and check the site.
def main [] {
    help main
}

# Build the site into dist.
def "main build" [] {
    tools-check $TOOLS_BUILD

    # everything dated takes the last commit's time, so the same sources build the same site
    let epoch = source-get-epoch
    $env.SOURCE_DATE_EPOCH = $epoch
    $env.FORCE_SOURCE_DATE = "1"
    let built = ($epoch | into int) * 1_000_000_000 | into datetime | date to-timezone UTC

    rm -rf $DIST
    mkdir $DIST $WORK
    ls $WORK | where name != $VENDOR | each {|entry| rm -rf $entry.name }
    # the banners take the site's own font, as a machine may have none
    $env.FONTCONFIG_FILE = $WORK | path join fonts.conf
    $"<fontconfig><dir>($FONTS)</dir><cachedir>($WORK | path join fontconfig)</cachedir></fontconfig>\n"
        | save $env.FONTCONFIG_FILE

    let site = site-get $built
    assets-render $site.palette
    $PACKAGES | par-each {|package| vendor-get $package }

    let pretex = $"\\def\\cvfingerprint{($site.fingerprint)}"
    let rendered = {
        pdf: {|| cv-render-pdf $site.cv-pdf $pretex }
        cv: {|| lwarp-render-fragment $CV ($WORK | path join cv-html) --pretex $pretex | get body | cv-split-sections }
        posts: {||
            if ($POSTS | path exists) { ls $POSTS } else { [] } | where type == dir | get name
                | par-each --keep-order {|directory| post-render $directory $site } | sort-by date --reverse
        }
    } | transpose name render | par-each {|job| { $job.name: (do $job.render) } } | into record

    index-render $site $rendered.cv $rendered.posts
    feeds-render $site $rendered.posts
    links-check
    print $"built ($DIST)"
}

# Serve the site on localhost and build it again on every change to its sources.
def "main serve" [
    --port: int = 8765 # the port to listen on
] {
    tools-check [python3]
    main build
    job spawn { ^python3 -m http.server --bind 127.0.0.1 -d $DIST $port }
    print $"serving on http://localhost:($port)"
    for event in (watch $ROOT) {
        if ($event.path | path relative-to $ROOT | path split | get 0?) in [build dist .git .devenv] { continue }
        # in a fresh nu, so a change to this script counts too
        try { ^$nu.current-exe ($ROOT | path join build.nu) build } catch { print "build failed" }
    }
}

# Check format, spelling, secrets and the last commit's message.
def "main check" [
    --staged # scan what is staged for secrets, not the history
] {
    tools-check $TOOLS_CHECK
    cd $ROOT
    let secrets = if $staged { [--staged] } else { [] }
    let failed = [
        [name run];
        [prettier {|| ^prettier --check . | complete }]
        [stylua {|| ^stylua --check --config-path tooling/stylua.toml src | complete }]
        [typos {|| ^typos --config tooling/typos.toml . | complete }]
        [gitleaks {|| ^gitleaks git --no-banner ...$secrets . | complete }]
    ] | par-each {|check| { name: $check.name, ...(do $check.run) } } | where exit_code != 0
    for check in $failed { print --stderr $"($check.name):\n($check.stdout)($check.stderr)" }
    if ($failed | is-not-empty) { error make { msg: $"failed: ($failed.name | str join ', ')" } }
    ^git log -1 --no-merges --format=%B | main commit check
    print "all checks passed"
}

# Check that a commit message on stdin is one conventional line, with at most reference trailers.
def "main commit check" []: string -> nothing {
    let lines = $in | lines | where {|line| ($line | is-not-empty) and not ($line starts-with "#") }
    if ($lines | get 0? | default "") !~ $COMMIT_PATTERN {
        error make { msg: $"not `type\(scope\): summary`, lowercase, without a period: ($lines | get 0?)" }
    }
    let body = $lines | skip 1 | where {|line| $line !~ '^(Refs|Spec): ' }
    if ($body | is-not-empty) { error make { msg: $"a commit is one line, with no body: ($body.0)" } }
}
