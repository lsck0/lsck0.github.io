# lsck0.github.io

My personal homepage, live at [lsck0.dev](https://lsck0.dev). It's one page of tabs, a blog and my CV as a PDF, all
built from the CV's LaTeX and a few markdown files.

## Build

One nushell script builds the site into `dist`.

```sh
nu build.nu
```

It needs `git`, `gpg`, `latexmk`, `lwarpmk`, `pandoc`, `pdflatex`, `pdftotext`, `rsvg-convert`, `tar` and
`woff2_compress`, and says which are missing. MathJax and Mermaid come from npm on the first build, checked against a
pinned sha256, and are served by the site itself.

The same sources build the same site, byte for byte. The build takes its time from the last commit, for the footer and
the CV's date alike.

## Preview

This serves the site on [localhost:8765](http://localhost:8765) and builds it again whenever a source changes.

```sh
nu build.nu serve
```

It needs `python3` on top. A failed build prints its error, and the next change builds again.

## Layout

| path              | what                                                          |
| ----------------- | ------------------------------------------------------------- |
| `content/cv`      | the CV, also the source of my name, links and the about tabs  |
| `content/posts`   | one directory per post, with a `main.md` or a `main.tex`      |
| `content/key.asc` | my PGP key, the source of the fingerprint on the site and CV  |
| `content/*.md`    | the imprint and privacy tabs                                  |
| `assets`          | stylesheet, script, logo and font, copied as they are         |
| `templates`       | pandoc templates, the lua filter and the LaTeX style of posts |

A post's date and title come from its front matter, or `\date` and `\title` in LaTeX. Its first paragraph becomes the
summary unless it sets a description.

## Deploy

GitHub Actions builds every push. Deploying to GitHub Pages is a manual run of the workflow for now.
