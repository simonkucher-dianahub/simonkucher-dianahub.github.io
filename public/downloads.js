// Installer download links, keyed by tool. This is the only place to change them.
// Leave a link empty ("") to show that tool's Download Installer button as disabled.
var DOWNLOADS = {
  factorstrat: "https://simonkuchernam-my.sharepoint.com/:u:/g/personal/sofia_moreno_simon-kucher_com/IQCnhKTgyUPiQ4ozTrSkZff5ARzNOYaXJsbNOiRRVpOHovY?e=g3jP2f&download=1",
  quickwins: "https://simonkuchernam-my.sharepoint.com/:u:/g/personal/sofia_moreno_simon-kucher_com/IQBfmvGyZoS_S4EbO9_057Q_AWf3dlkqICtEou2BhF76jr4?e=GewDDw&download=1",
  compol: ""
};

// Version shown on Download Installer buttons marked data-show-version (the tool pages).
// Leave out a tool to show no version.
var VERSIONS = {
  factorstrat: "0.4.6-beta", // auto-updated by scripts/publish-installers.sh
  quickwins: "0.4.2-beta" // auto-updated by scripts/publish-installers.sh
};

// Point every <a data-download="tool"> at its installer link
document.addEventListener("DOMContentLoaded", function () {
  document.querySelectorAll("a[data-download]").forEach(function (link) {
    var tool = link.getAttribute("data-download");
    var url = DOWNLOADS[tool];
    var version = VERSIONS[tool];
    if (url && version && link.hasAttribute("data-show-version")) {
      var label = document.createElement("span");
      label.className = "download-version";
      label.textContent = "v" + version;
      link.insertBefore(label, link.querySelector("svg"));
    }
    if (url) {
      link.href = url;
      link.classList.remove("is-disabled");
      link.removeAttribute("aria-disabled");
    } else {
      link.removeAttribute("href");
      link.classList.add("is-disabled");
      link.setAttribute("aria-disabled", "true");
    }
  });
});
