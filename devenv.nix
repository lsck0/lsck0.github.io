{ pkgs, ... }:

{
  packages = with pkgs; [
    git
    gitleaks
    gnupg
    gnutar
    librsvg
    nushell
    pandoc
    poppler-utils
    prettier
    python3
    stylua
    typos
    woff2
    (texliveSmall.withPackages (
      tex: with tex; [
        academicons
        bigintcalc
        bitset
        capt-of
        catchfile
        cleveref
        comment
        enumitem
        environ
        etoolbox
        eulervm
        fancyhdr
        figureversions
        fontawesome5
        fontaxes
        gettitlestring
        ifmtarg
        ifplatform
        ifptex
        latexmk
        lwarp
        microtype
        newfloat
        newpx
        newtx
        newunicodechar
        pgf
        printlen
        refcount
        trimspaces
        txfonts
        upquote
        verifycommand
        xifthen
        xkeyval
        xpatch
        xstring
      ]
    ))
  ];

  enterShell = "git config core.hooksPath tooling/git-hooks";
}
