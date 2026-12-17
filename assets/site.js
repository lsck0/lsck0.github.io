const copy = async (button, text) => {
  const label = button.textContent;
  try {
    await navigator.clipboard.writeText(text);
    button.textContent = "[COPIED]";
  } catch {
    button.textContent = "[FAILED]";
  }
  setTimeout(() => (button.textContent = label), 1500);
};

// the nav marks its tab by colour; this tells a screen reader too
const tab = () => {
  const blog = document.querySelector("article") !== null;
  const target = document.getElementById(location.hash.slice(1));
  const current = blog
    ? "/#blog"
    : "/" + (target?.classList.contains("tab") ? location.hash : "#home");
  for (const link of document.querySelectorAll("nav a")) {
    if (link.getAttribute("href") === current)
      link.setAttribute("aria-current", "page");
    else link.removeAttribute("aria-current");
  }
};
tab();
window.addEventListener("hashchange", tab);

document.getElementById("key-copy")?.addEventListener("click", (event) => {
  copy(event.currentTarget, document.getElementById("key-text").textContent);
});

// a [COPY] over a post's code, display math or diagram; the button sits beside the element, as mermaid and mathjax
// replace what is inside it
const copyable = (element, text) => {
  const box = document.createElement("div");
  box.className = "copyable";
  element.replaceWith(box);
  box.append(element);
  const actions = document.createElement("div");
  actions.className = "copy-actions";
  const button = document.createElement("button");
  button.type = "button";
  button.textContent = "[COPY]";
  button.addEventListener("click", () => copy(button, text));
  actions.append(button);
  box.append(actions);
};

// read now: mermaid.js draws over its source later
for (const diagram of document.querySelectorAll("article pre.mermaid"))
  copyable(diagram, diagram.textContent.trim());
for (const code of document.querySelectorAll("article pre:not(.mermaid)"))
  copyable(code, code.textContent);

window.MathJax?.startup?.promise?.then(() => {
  for (const item of MathJax.startup.document.math) {
    if (item.display && item.typesetRoot?.closest("article"))
      copyable(item.typesetRoot, item.math.trim());
  }
});
