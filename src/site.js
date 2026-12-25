const COPY_LABEL = "[copy]";
const COPY_LABEL_DONE = "[copied]";
const COPY_LABEL_FAILED = "[failed]";
const COPY_LABEL_RESET_MS = 1500;

const copyButtonBind = (button, text) => {
  button.addEventListener("click", async () => {
    try {
      await navigator.clipboard.writeText(text);
      button.textContent = COPY_LABEL_DONE;
    } catch {
      button.textContent = COPY_LABEL_FAILED;
    }
    setTimeout(() => (button.textContent = COPY_LABEL), COPY_LABEL_RESET_MS);
  });
};

// the button sits beside the element, as mermaid and mathjax replace what is inside it
const copyButtonAttach = (element, text) => {
  const box = document.createElement("div");
  box.className = "copyable";
  element.replaceWith(box);
  const actions = document.createElement("div");
  actions.className = "copy-actions";
  const button = document.createElement("button");
  button.type = "button";
  button.textContent = COPY_LABEL;
  copyButtonBind(button, text);
  actions.append(button);
  box.append(element, actions);
};

// the nav marks its tab by colour, this tells a screen reader too
const navCurrentSet = () => {
  const isPost = document.body.classList.contains("post");
  const target = document.getElementById(location.hash.slice(1));
  const current = isPost ? "/#blog" : "/" + (target?.classList.contains("tab") ? location.hash : "#home");
  for (const link of document.querySelectorAll("nav a")) {
    link.ariaCurrent = link.getAttribute("href") === current ? "page" : null;
  }
};

navCurrentSet();
window.addEventListener("hashchange", navCurrentSet);

const key = document.getElementById("key-text");
if (key) copyButtonBind(document.getElementById("key-copy"), key.textContent);

for (const code of document.querySelectorAll("article pre")) {
  copyButtonAttach(code, code.classList.contains("mermaid") ? code.textContent.trim() : code.textContent);
}

window.MathJax?.startup?.promise?.then(() => {
  for (const item of MathJax.startup.document.math) {
    if (item.display && item.typesetRoot?.closest("article")) copyButtonAttach(item.typesetRoot, item.math.trim());
  }
});
