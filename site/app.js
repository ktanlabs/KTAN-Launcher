(() => {
  "use strict";

  const REPO = "ktanlabs/KTAN-Launcher";
  const $ = (sel, root = document) => root.querySelector(sel);
  const $$ = (sel, root = document) => Array.from(root.querySelectorAll(sel));
  const reduceMotion = window.matchMedia("(prefers-reduced-motion: reduce)");

  /* ---------- Gezinti ---------- */
  const nav = $(".nav");
  const onScroll = () => {
    if (nav) nav.dataset.scrolled = String(window.scrollY > 8);
  };
  onScroll();
  window.addEventListener("scroll", onScroll, { passive: true });

  const menuBtn = $(".menu");
  const drawer = $("#drawer");
  const setMenu = (open) => {
    if (!menuBtn || !drawer) return;
    menuBtn.setAttribute("aria-expanded", String(open));
    menuBtn.setAttribute("aria-label", open ? "Menüyü kapat" : "Menüyü aç");
    drawer.hidden = !open;
  };
  menuBtn?.addEventListener("click", () => {
    setMenu(menuBtn.getAttribute("aria-expanded") !== "true");
  });
  drawer?.addEventListener("click", (e) => {
    if (e.target.closest("a")) setMenu(false);
  });
  document.addEventListener("keydown", (e) => {
    if (e.key === "Escape") setMenu(false);
  });
  document.addEventListener("click", (e) => {
    if (!e.target.closest(".nav")) setMenu(false);
  });

  /* ---------- Basma efekti: dokununca küçül ---------- */
  const press = (target, on) => {
    const el = target?.closest?.(".press, .btn, .icon-btn");
    if (el) el.classList.toggle("is-pressed", on);
  };
  document.addEventListener("pointerdown", (e) => press(e.target, true), { passive: true });
  ["pointerup", "pointercancel", "blur"].forEach((type) => {
    window.addEventListener(type, () => {
      $$(".is-pressed").forEach((el) => el.classList.remove("is-pressed"));
    }, { passive: true });
  });
  document.addEventListener("pointerout", (e) => {
    if (!e.relatedTarget) press(e.target, false);
  }, { passive: true });

  /* ---------- Görünüme girince belir ---------- */
  const revealEls = $$(".reveal");
  if (reduceMotion.matches || !("IntersectionObserver" in window)) {
    revealEls.forEach((el) => el.classList.add("in"));
  } else {
    const io = new IntersectionObserver(
      (entries) => {
        entries.forEach((entry) => {
          if (entry.isIntersecting) {
            entry.target.classList.add("in");
            io.unobserve(entry.target);
          }
        });
      },
      { rootMargin: "0px 0px -8% 0px", threshold: 0.06 }
    );
    revealEls.forEach((el) => io.observe(el));
  }

  /* ---------- Canlı sürüm bilgisi (GitHub) ---------- */
  const applyRelease = (rel) => {
    if (!rel) return;
    const tag = typeof rel.tag_name === "string" ? rel.tag_name.trim() : "";
    if (!tag) return;

    const match = tag.match(/^(.*?)-build-(\d+)$/i);
    const version = match ? match[1] : tag;
    const build = match ? `build ${match[2]}` : "";

    const assets = Array.isArray(rel.assets) ? rel.assets : [];
    const ipa = assets.find((a) => typeof a.name === "string" && /\.ipa$/i.test(a.name));
    const ipaUrl = ipa && typeof ipa.browser_download_url === "string"
      ? ipa.browser_download_url
      : (typeof rel.html_url === "string" ? rel.html_url : "https://github.com/" + REPO + "/releases/latest");

    const verPill = $("#verPill");
    const buildPill = $("#buildPill");
    if (verPill) verPill.textContent = version;
    if (buildPill) buildPill.textContent = build || tag;

    $$(".js-dl").forEach((link) => {
      link.href = ipaUrl;
      link.setAttribute("title", `${version} · imzasız IPA indir`);
    });
  };

  const yearEl = $("#year");
  if (yearEl) yearEl.textContent = String(new Date().getFullYear());

  fetch(`https://api.github.com/repos/${REPO}/releases/latest`, {
    headers: { Accept: "application/vnd.github+json" },
  })
    .then((res) => (res.ok ? res.json() : Promise.reject(new Error(res.statusText))))
    .then(applyRelease)
    .catch(() => {
      /* Çevrimdışı veya API sınırı: sayfadaki sabit sürüm bilgisi kalır. */
    });
})();
