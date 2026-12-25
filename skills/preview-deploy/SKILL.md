---
name: preview-deploy
description: Showing Luca a rendered change and deploying the site to lsck0.dev. Load before committing or deploying anything visible.
---

# preview-deploy

1. Run `nu build.nu build`.
2. Render what changed. A page is screenshotted from `nu build.nu serve`, in the dark and the light scheme and at phone
   width. The CV is `pdftoppm -r 100 -png dist/luca_sandrock_cv.pdf <scratch>/cv`.
3. Give Luca the images and ask whether to deploy. A yes covers that version only.
4. On a yes, commit and push. Every push builds the site in GitHub Actions and publishes nothing.
5. Run `gh workflow run deploy.yml`, then check that `https://lsck0.dev` serves the change.
