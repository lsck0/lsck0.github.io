---
name: write-post
description: Adding or editing a blog post, its fields, math and diagrams. Load when touching content/posts.
---

# write-post

A post is a directory `content/posts/<slug>` with a `main.md` or a `main.tex`. Every other file in it is copied beside
the page.

1. Write the fields. Only the date is required, as `YYYY-MM-DD`.

   | field       | `main.md`     | `main.tex`         | default             |
   | ----------- | ------------- | ------------------ | ------------------- |
   | title       | `title`       | `\title`           | the slug            |
   | date        | `date`        | `\date`            | none                |
   | description | `description` | `\postdescription` | the first paragraph |
   | image       | `image`       | `\postimage`       | a generated banner  |

2. Write the text. Markdown takes `$...$` math, `mermaid` code blocks, and footnotes, which become sidenotes and hold
   paragraphs only. LaTeX loads `\usepackage{post}` for the two `\post...` commands and for `\mathmacro`.
3. Run `nu build.nu build`. It stops on a missing image and on a title over three lines of 18 characters.
4. Show the page as `preview-deploy` says.
