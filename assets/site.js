const COPY = "[COPY]";

const copyOnClick = (button, text) => {
  button.addEventListener("click", async () => {
    try {
      await navigator.clipboard.writeText(text);
      button.textContent = "[COPIED]";
    } catch {
      button.textContent = "[FAILED]";
    }
    setTimeout(() => (button.textContent = COPY), 1500);
  });
};

// the nav marks its tab by colour; this tells a screen reader too
const tab = () => {
  const blog = document.body.classList.contains("post");
  const target = document.getElementById(location.hash.slice(1));
  const current = blog ? "/#blog" : "/" + (target?.classList.contains("tab") ? location.hash : "#home");
  for (const link of document.querySelectorAll("nav a")) {
    link.ariaCurrent = link.getAttribute("href") === current ? "page" : null;
  }
};
tab();
window.addEventListener("hashchange", tab);

const key = document.getElementById("key-text");
if (key) copyOnClick(document.getElementById("key-copy"), key.textContent);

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
  button.textContent = COPY;
  copyOnClick(button, text);
  actions.append(button);
  box.append(actions);
};

// read now: mermaid.js draws over its source later
for (const diagram of document.querySelectorAll("article pre.mermaid")) copyable(diagram, diagram.textContent.trim());
for (const code of document.querySelectorAll("article pre:not(.mermaid)")) copyable(code, code.textContent);

window.MathJax?.startup?.promise?.then(() => {
  for (const item of MathJax.startup.document.math) {
    if (item.display && item.typesetRoot?.closest("article")) copyable(item.typesetRoot, item.math.trim());
  }
});
