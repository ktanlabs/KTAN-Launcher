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

  const SRV_HOST_FALLBACK = SERVER;
  const SRV_TTL = 10 * 60 * 1000;
  let srvCache = null;

  async function fetchWithTimeout(url, options, ms) {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), ms);
    try {
      return await fetch(url, { ...options, signal: controller.signal });
    } finally {
      clearTimeout(timer);
    }
  }

  // Sunucu SRV kaydını her tarayıcının erişebildiği DNS-over-HTTPS uçlarından
  // çöz. Sağlayıcılara alan adı yerine gerçek hedef:port sorulur; böylece
  // önbellekteki eski "çevrimiçi" yanıtı sunucu kapandıktan sonra da kalmasın.
  async function resolveServerTarget() {
    if (srvCache && Date.now() - srvCache.at < SRV_TTL) return srvCache.value;
    const resolvers = [
      `https://cloudflare-dns.com/dns-query?name=${encodeURIComponent(`_minecraft._tcp.${SERVER}`)}&type=SRV`,
      `https://dns.google/resolve?name=${encodeURIComponent(`_minecraft._tcp.${SERVER}`)}&type=SRV`,
    ];
    let found = null;
    for (const url of resolvers) {
      try {
        const res = await fetchWithTimeout(url, { headers: { Accept: "application/dns-json" } }, 4000);
        if (!res.ok) continue;
        const data = await res.json();
        const answer = (Array.isArray(data.Answer) ? data.Answer : [])
          .find((a) => a && a.type === 33 && typeof a.data === "string");
        if (!answer) continue;
        const parts = answer.data.trim().split(/\s+/);
        if (parts.length < 4) continue;
        const port = Number(parts[2]);
        const host = parts[3].replace(/\.$/, "");
        if (!host || !Number.isInteger(port) || port < 1 || port > 65535) continue;
        found = { host, port, target: `${host}:${port}` };
        break;
      } catch {
        /* Sıradaki çözümleyiciyi dene. */
      }
    }
    if (!found) found = { host: SRV_HOST_FALLBACK, port: SRV_PORT, target: `${SRV_HOST_FALLBACK}:${SRV_PORT}` };
    srvCache = { at: Date.now(), value: found };
    return found;
  }

  const isStale = (d, retrievedAt, cacheHit) => {
    if (cacheHit === true) {
      if (!Number.isFinite(retrievedAt) || retrievedAt <= 0) return true;
      const ms = retrievedAt < 1e12 ? retrievedAt * 1000 : retrievedAt;
      return Date.now() - ms > 45000;
    }
    if (cacheHit === false) return false;
    return false;
  };

  const PROVIDERS = [
    {
      name: "mcsrvstat",
      build: (target) => `https://api.mcsrvstat.us/3/${target}`,
      parse(d) {
        const stale = isStale(d, Number(d.debug?.cachetime) || 0, d.debug?.cachehit);
        if (d.online !== true) return { online: false, stale };
        return {
          online: true,
          stale,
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
      build: (target) => `https://api.mc-status.com/v1/status/java/${target}`,
      parse(d) {
        if (d.online !== true) return { online: false, stale: false };
        return {
          online: true,
          stale: false,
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
      build: (target) => `https://api.mcstatus.io/v2/status/java/${target}`,
      parse(d) {
        const stale = isStale(d, Number(d.retrieved_at), d.debug?.cachehit);
        if (d.online !== true) return { online: false, stale };
        return {
          online: true,
          stale,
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
    const { target } = await resolveServerTarget();
    const results = await Promise.allSettled(PROVIDERS.map(async (p) => {
      const res = await fetchWithTimeout(p.build(encodeURI(target)), {
        headers: { Accept: "application/json" },
        cache: "no-store",
      }, 7000);
      if (!res.ok) {
        // 400/404: adres yok veya herkese açık değil; sunucu kapalı sayılır.
        if (res.status === 400 || res.status === 404) return { online: false, definitive: true, stale: false, ping: null };
        throw new Error(`HTTP ${res.status}`);
      }
      const data = await res.json();
      return { ...p.parse(data), definitive: true };
    }));

    const answers = results
      .filter((r) => r.status === "fulfilled" && r.value)
      .map((r) => r.value);
    const fresh = answers.filter((a) => !a.stale);
    const freshOnline = fresh.find((a) => a.online === true);
    const freshOffline = fresh.some((a) => a.online === false);
    const anyOffline = answers.some((a) => a.online === false);
    const pickOnline = (answer) => {
      const pings = fresh
        .filter((a) => a.online === true)
        .map((a) => a.ping)
        .filter((v) => typeof v === "number" && v > 0);
      return {
        state: "online",
        data: answer,
        ping: typeof answer.ping === "number" && answer.ping > 0 ? answer.ping : (pings[0] ?? null),
      };
    };

    // Taze bir "çevrimdışı" yanıtı, önbellekten gelen eski "çevrimiçi" yanıtını yener.
    if (freshOnline) return pickOnline(freshOnline);
    if (freshOffline) return { state: "offline" };
    if (anyOffline) return { state: "offline" };
    // Yalnızca bayat "çevrimiçi" yanıtlar varsa çevrimiçi gösterme.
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
  document.addEventListener("visibilitychange", () => {
    if (document.visibilityState === "visible") refreshStatus();
  });
  window.addEventListener("pageshow", (event) => {
    if (event.persisted) refreshStatus();
  });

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
