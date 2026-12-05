---
title: Hello World
date: 2026-12-05
description: Brief explanation of this page and logo.
---

![My logo next to the post title.](banner.png)

I'm not sure if I will ever use this system, but better to have it and not need it, I guess.
In any case, this page is just a simple statically generated page using pandoc and lwarp, as shown below.
The logo is the 26th roots of unity in the complex plane, one for every letter of the English alphabet. The path then
spells out my handle `lsck0`.

```mermaid
flowchart LR
    cv[cv/main.tex] -->|latexmk| pdf[luca_sandrock_cv.pdf]
    cv -->|lwarp| tabs[about, publications, projects]
    md[posts/*/main.md] -->|pandoc| posts[blog posts]
    tex[posts/*/main.tex] -->|lwarp| posts
    tabs --> index[index.html]
    posts --> index
    posts --> feeds[rss.xml, sitemap.xml, llms.txt]
```
