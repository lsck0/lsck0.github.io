# lsck0.github.io

My personal homepage, live at [lsck0.dev](https://lsck0.dev). It's one page of tabs, a blog and my CV as a PDF, all
built from the CV's LaTeX and a few markdown files.

## Get it

[devenv](https://devenv.sh) brings every tool the build needs, at pinned versions.

```sh
git clone https://github.com/lsck0/lsck0.github.io
cd lsck0.github.io
devenv shell
```

## Run it

This serves the site on `localhost:8765` and builds it again whenever a source changes.

```sh
nu build.nu serve
```

This builds it once, into `dist`.

```sh
nu build.nu build
```

Run bare, the script lists all its commands.
