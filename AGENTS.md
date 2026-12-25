# AGENTS.md

## Skills

Load the skill a task needs from `skills/<name>/SKILL.md`.

| skill            | use it for                                                        |
| ---------------- | ----------------------------------------------------------------- |
| `write-post`     | adding or editing a blog post, its fields, math and diagrams      |
| `preview-deploy` | showing Luca a rendered change, deploying the site to `lsck0.dev` |

## Commands

Run them inside `devenv shell`, which also sets the git hooks.

```sh
nu build.nu build    # the site into dist, fails on a dead internal link
nu build.nu check    # format, spelling, secrets, the last commit's message
nu build.nu serve    # localhost:8765, builds again on a change
```

## Layout

| path              | what                                                                           |
| ----------------- | ------------------------------------------------------------------------------ |
| `build.nu`        | the one entry point, builds everything                                         |
| `content/cv`      | the CV, also the source of the name, the links and the about tabs              |
| `content/posts`   | one directory per post                                                         |
| `content/key.asc` | the PGP key, the source of the fingerprint on the site and the CV              |
| `content/*.md`    | the imprint and privacy tabs                                                   |
| `src`             | stylesheet, script, and in `src/templates` the pandoc templates and lua filter |
| `assets`          | logo, brand icons and font                                                     |
| `tooling`         | linter configs and git hooks                                                   |

## Rules

- Never commit, push or deploy a visual change to the site or the CV before Luca has seen a rendered preview of that
  version and said yes (Luca, 2026-12-18).
- Commit straight to `master`, one conventional line, checked by the `commit-msg` hook.

## Gotchas

- The build reads the `\cv...` macros in `content/cv/main.tex` by regex, so each stays on one line as
  `\newcommand{\cvname}{...}`.
- The build reads the two `:root` blocks of `src/style.css` for the banners and icons, so colours stay six digit hex.
- `src/templates` is kept from prettier, which breaks pandoc's `$...$` syntax.
- The CV is rendered twice, by latexmk for the PDF and by lwarp for the tabs. `\ifcvhtml` in `content/cv/header.sty`
  tells them apart. The tabs drop its MathJax preamble, so math there uses no macros of its own, only `\operatorname`.
- Every date comes from the last commit, so an uncommitted change shows the old one.
