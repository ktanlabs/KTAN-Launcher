(() => {
  "use strict";

  const SERVER = "ktanlabs.cc.cd";
  const SRV_PORT = 29931;
  const REPO = "ktanlabs/KTAN-Launcher";
  const LOGO = "assets/logo-mark.webp";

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

  /* ---------- Basma efekti ---------- */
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

  /* ---------- Sunucu adresini kopyala ---------- */
  const copyLive = $("#copyLive");
  const copyText = async (text) => {
    try {
      await navigator.clipboard.writeText(text);
      return true;
    } catch {
      const area = document.createElement("textarea");
      area.value = text;
      area.setAttribute("readonly", "");
      area.style.position = "fixed";
      area.style.opacity = "0";
      document.body.appendChild(area);
      area.select();
      let ok = false;
      try {
        ok = document.execCommand("copy");
      } catch {
        ok = false;
      }
      area.remove();
      return ok;
    }
  };

  const copyBtns = $$(".js-copy-ip");
  const copyTimers = new WeakMap();
  const resetCopy = (btn) => {
    btn.classList.remove("ok");
    const label = $(".copy-label", btn) || $(".ip-btn-txt", btn);
    if (label) label.textContent = btn.classList.contains("ip-field") ? "Kopyala" : "IP'yi kopyala";
    clearTimeout(copyTimers.get(btn));
  };
  copyBtns.forEach((btn) => {
    btn.addEventListener("click", async () => {
      const text = btn.dataset.copy || SERVER;
      const ok = await copyText(text);
      copyBtns.forEach((other) => { if (other !== btn) resetCopy(other); });
      btn.classList.toggle("ok", ok);
      const label = $(".copy-label", btn) || $(".ip-btn-txt", btn);
      if (label) label.textContent = ok ? "Kopyalandı" : "Kopyalanamadı";
      if (copyLive) copyLive.textContent = ok ? `Sunucu adresi kopyalandı: ${text}` : "Adres kopyalanamadı.";
      clearTimeout(copyTimers.get(btn));
      copyTimers.set(btn, setTimeout(() => {
        resetCopy(btn);
        if (copyLive) copyLive.textContent = "";
      }, 2300));
    });
  });

  /* ---------- Canlı sunucu durumu ---------- */
  const statusPillEls = $$(".js-status");
  const statusCard = $("#durum");
  const refreshBtn = $("#refreshStatus");
  const els = {
    players: $("#players"),
    playersLbl: $("#playersLbl"),
    motd: $("#motd"),
    version: $("#version"),
    ping: $("#ping"),
    checked: $("#checked"),
    icon: $("#serverIcon"),
    list: $("#playerList"),
  };

  const setStatus = (state, text) => {
    statusPillEls.forEach((el) => {
      el.dataset.state = state;
      const label = $(".js-status-text", el);
      if (label) label.textContent = text;
    });
  };

  const timeFmt = () => {
    try {
      return new Intl.DateTimeFormat("tr-TR", { hour: "2-digit", minute: "2-digit" }).format(new Date());
    } catch {
      return new Date().toTimeString().slice(0, 5);
    }
  };

  const cleanNames = (list) => (Array.isArray(list) ? list : [])
    .map((p) => (typeof p === "string" ? p : (p && (p.name_clean || p.name)) || ""))
    .filter(Boolean);

  const PROVIDERS = [
    {
      name: "mcsrvstat",
      url: `https://api.mcsrvstat.us/3/${SERVER}`,
      parse(d) {
        if (d.online !== true) return { online: false };
        return {
          online: true,
          players: d.players?.online,
          max: d.players?.max,
          version: typeof d.version === "string" ? d.version : "",
          motd: Array.isArray(d.motd?.clean) ? d.motd.clean.join(" ") : "",
          icon: typeof d.icon === "string" ? d.icon : "",
          ping: d.debug?.ping,
          list: cleanNames(d.players?.list),
        };
      },
    },
    {
      name: "mc-status",
      url: `https://api.mc-status.com/v1/status/java/${SERVER}`,
      parse(d) {
        if (d.online !== true) return { online: false };
        return {
          online: true,
          players: d.players?.online,
          max: d.players?.max,
          version: d.version?.name || "",
          motd: d.motd?.clean || "",
          icon: typeof d.icon === "string" ? d.icon : "",
          ping: d.latency,
          list: cleanNames(d.players?.list),
        };
      },
    },
    {
      name: "mcstatus",
      url: `https://api.mcstatus.io/v2/status/java/${SERVER}:${SRV_PORT}`,
      parse(d) {
        if (d.online !== true) return { online: false };
        return {
          online: true,
          players: d.players?.online,
          max: d.players?.max,
          version: d.version?.name_clean || d.version?.name_raw || "",
          motd: d.motd?.clean || "",
          icon: typeof d.icon === "string" ? d.icon : "",
          ping: null,
          list: cleanNames(d.players?.list),
        };
      },
    },
  ];

  async function checkProviders() {
    const results = await Promise.allSettled(PROVIDERS.map(async (p) => {
      const res = await fetch(p.url, { headers: { Accept: "application/json" }, cache: "no-store" });
      if (!res.ok) {
        // 400/404: adres yok veya herkese açık değil; sunucu kapalı sayılır.
        if (res.status === 400 || res.status === 404) return { online: false, definitive: true, ping: null };
        throw new Error(`HTTP ${res.status}`);
      }
      const data = await res.json();
      return { ...p.parse(data), definitive: true };
    }));

    const answers = results
      .filter((r) => r.status === "fulfilled" && r.value)
      .map((r) => r.value);
    const online = answers.find((r) => r.online === true);

    if (online) {
      const pings = answers.map((r) => r.ping).filter((v) => typeof v === "number" && v > 0);
      return {
        state: "online",
        data: online,
        ping: typeof online.ping === "number" && online.ping > 0 ? online.ping : (pings[0] ?? null),
      };
    }
    if (answers.some((r) => r.online === false)) return { state: "offline" };
    return { state: "error" };
  }

  const renderPlayers = (names) => {
    const list = els.list;
    if (!list) return;
    list.textContent = "";
    if (!Array.isArray(names) || names.length === 0) {
      list.hidden = true;
      return;
    }
    names.slice(0, 12).forEach((name) => {
      const chip = document.createElement("span");
      chip.className = "player";
      const img = document.createElement("img");
      img.src = `https://mc-heads.net/avatar/${encodeURIComponent(name)}/40`;
      img.alt = "";
      img.width = 22;
      img.height = 22;
      img.loading = "lazy";
      img.addEventListener("error", () => img.remove());
      const txt = document.createElement("span");
      txt.textContent = name;
      chip.append(img, txt);
      list.appendChild(chip);
    });
    if (names.length > 12) {
      const more = document.createElement("span");
      more.className = "player more";
      more.textContent = `+${names.length - 12}`;
      list.appendChild(more);
    }
    list.hidden = false;
  };

  const applyStatus = (result) => {
    const { state, data, ping } = result;
    if (els.checked) els.checked.textContent = timeFmt();

    if (state === "online") {
      setStatus("online", "Çevrimiçi");
      const online = Number.isFinite(data.players) ? data.players : 0;
      const max = Number.isFinite(data.max) && data.max > 0 ? data.max : null;
      if (els.players) els.players.textContent = max ? `${online} / ${max}` : String(online);
      if (els.playersLbl) els.playersLbl.textContent = "oyuncu çevrimiçi";
      if (els.motd) els.motd.textContent = (data.motd || "").trim() || "Minecraft: Java Edition sunucusu.";
      if (els.version) els.version.textContent = (data.version || "").trim() || "—";
      if (els.ping) els.ping.textContent = typeof ping === "number" && ping > 0 ? `${Math.round(ping)} ms` : "—";
      if (els.icon) {
        if (/^(data:image\/|https:\/\/)/.test(data.icon || "")) {
          els.icon.onerror = () => { els.icon.onerror = null; els.icon.src = LOGO; };
          els.icon.src = data.icon;
        } else {
          els.icon.src = LOGO;
        }
      }
      renderPlayers(data.list);
      return;
    }

    renderPlayers([]);
    if (els.icon) els.icon.src = LOGO;
    if (els.version) els.version.textContent = "—";
    if (els.ping) els.ping.textContent = "—";

    if (state === "offline") {
      setStatus("offline", "Kapalı");
      if (els.players) els.players.textContent = "—";
      if (els.playersLbl) els.playersLbl.textContent = "Sunucu şu an kapalı";
      if (els.motd) els.motd.textContent = "Sunucu açıldığında oyuncu sayısı, sürüm ve ping burada görünecek.";
      return;
    }

    setStatus("error", "Kontrol edilemedi");
    if (els.players) els.players.textContent = "—";
    if (els.playersLbl) els.playersLbl.textContent = "Durum bilgisi alınamadı";
    if (els.motd) els.motd.textContent = "Sunucuya şu an ulaşılamıyor. Yenile'ye basıp tekrar dene.";
  };

  let checking = false;
  async function refreshStatus() {
    if (checking) return;
    checking = true;
    refreshBtn?.classList.add("is-loading");
    refreshBtn?.setAttribute("disabled", "");
    statusCard?.setAttribute("aria-busy", "true");
    let result;
    try {
      result = await checkProviders();
    } catch {
      result = { state: "error" };
    }
    applyStatus(result);
    statusCard?.setAttribute("aria-busy", "false");
    refreshBtn?.classList.remove("is-loading");
    refreshBtn?.removeAttribute("disabled");
    checking = false;
  }

  refreshBtn?.addEventListener("click", refreshStatus);
  refreshStatus();
  setInterval(() => {
    if (document.visibilityState === "visible") refreshStatus();
  }, 60000);

  /* ---------- Launcher sürüm bilgisi (GitHub) ---------- */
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
      : (typeof rel.html_url === "string" ? rel.html_url : `https://github.com/${REPO}/releases/latest`);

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
