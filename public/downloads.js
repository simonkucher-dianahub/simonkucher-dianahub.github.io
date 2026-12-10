var DOWNLOADS = {
  factorstrat: "https://simonkuchernam-my.sharepoint.com/:u:/g/personal/sofia_moreno_simon-kucher_com/IQCnhKTgyUPiQ4ozTrSkZff5ARzNOYaXJsbNOiRRVpOHovY?e=g3jP2f&download=1",
  quickwins: "https://simonkuchernam-my.sharepoint.com/:u:/g/personal/sofia_moreno_simon-kucher_com/IQBfmvGyZoS_S4EbO9_057Q_AWf3dlkqICtEou2BhF76jr4?e=GewDDw&download=1",
  compol: ""
};

var VERSIONS = {
  factorstrat: "1.0.0-beta", // auto-updated by scripts/publish-installers.sh
  quickwins: "0.4.2-beta" // auto-updated by scripts/publish-installers.sh
};

var CHECKSUMS = {
  factorstrat: "8ca8b9edab3b4901118a85af249a1fe106434942ac89db89338cb15fcd1ef672", // auto-updated by scripts/publish-installers.sh (sha256)
  quickwins: "f80aff833cd3ba386aa935fbdd3d9f80d278ffe54e7ec4d1993e203e041087df" // auto-updated by scripts/publish-installers.sh (sha256)
};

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

  document.querySelectorAll("[data-checksum]").forEach(function (panel) {
    var tool = panel.getAttribute("data-checksum");
    var hash = CHECKSUMS[tool];
    if (!hash || !DOWNLOADS[tool]) return;
    panel.querySelector(".tool-checksum-value").textContent = hash;
    var version = panel.querySelector(".tool-checksum-version");
    if (version && VERSIONS[tool]) version.textContent = " v" + VERSIONS[tool];
    var button = panel.querySelector(".tool-checksum-copy");
    button.addEventListener("click", function () {
      navigator.clipboard.writeText(hash).then(function () {
        button.textContent = "Copied";
        setTimeout(function () { button.textContent = "Copy"; }, 1500);
      });
    });
    panel.hidden = false;
  });
});
