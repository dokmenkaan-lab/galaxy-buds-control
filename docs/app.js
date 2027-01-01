(() => {
  "use strict";

  // =========================================================================
  // 1. Model Catalog (Mirrors GalaxyBudsModel.swift)
  // =========================================================================
  const MODELS = [
    {
      id: "buds4Pro",
      name: "Galaxy Buds4 Pro",
      short: "Buds4 Pro",
      code: "SM-R640",
      form: "bladeStem",
      bladeLights: false,
      tr: {
        form: "Blade-Stem · Dikey Şarj Kutusu",
        noise: "ANC (5 Seviye), Ortam Sesi (5 Seviye + Ekstra Yüksek), Adaptif Mod",
        eq: "6 Donanım Ön Ayarı + 9-Bant Özel EQ (63 Hz – 16 kHz)",
        gesture: "Sap Sıkma, Kaydırarak Ses Ayarı, Çıkarınca Duraklatma",
        extra: "Ses Algılama, Siren Algılama, Adaptif Ses Seviyesi, Tek Kulaklıkta ANC",
        colors: "Black, White, Apricot (0x0167 – 0x0169)",
        caption: "Adaptif gürültü kontrolü, 5 kademeli ANC/Ortam ve 9-bant özel ekolayzer."
      },
      en: {
        form: "Blade-Stem · Vertical Charging Case",
        noise: "ANC (5-Step), Ambient (5-Step + Extra High), Adaptive Mode",
        eq: "6 Hardware Presets + 9-Band Custom EQ (63 Hz – 16 kHz)",
        gesture: "Stem Pinch, Swipe for Volume, Pause Media When Removed",
        extra: "Voice Detect, Siren Detect, Adaptive Volume, One-Earbud ANC",
        colors: "Black, White, Apricot (0x0167 – 0x0169)",
        caption: "Adaptive noise control, 5-step ANC & Ambient, and 9-band custom equalizer."
      }
    },
    {
      id: "buds4",
      name: "Galaxy Buds4",
      short: "Buds4",
      code: "SM-R540",
      form: "bladeStem",
      bladeLights: false,
      tr: {
        form: "Blade-Stem · Dikey Şarj Kutusu",
        noise: "ANC (5 Seviye), Ortam Sesi (3 Seviye)",
        eq: "6 Donanım Ön Ayarı + 9-Bant Özel EQ (63 Hz – 16 kHz)",
        gesture: "Sap Sıkma, Kaydırarak Ses Ayarı, Çıkarınca Duraklatma",
        extra: "Adaptif Ses Seviyesi, Tek Kulaklıkta ANC, Kulaklık Bul",
        colors: "Black, White (0x0163 – 0x0164)",
        caption: "5 kademeli ANC, Adaptif Ses Seviyesi ve 9-bant özel ekolayzer."
      },
      en: {
        form: "Blade-Stem · Vertical Charging Case",
        noise: "ANC (5-Step), Ambient (3-Step)",
        eq: "6 Hardware Presets + 9-Band Custom EQ (63 Hz – 16 kHz)",
        gesture: "Stem Pinch, Swipe for Volume, Pause Media When Removed",
        extra: "Adaptive Volume, One-Earbud ANC, Find My Earbuds",
        colors: "Black, White (0x0163 – 0x0164)",
        caption: "5-step ANC strength, Adaptive Volume, and 9-band custom equalizer."
      }
    },
    {
      id: "buds3Pro",
      name: "Galaxy Buds3 Pro",
      short: "Buds3 Pro",
      code: "SM-R630",
      form: "bladeStem",
      bladeLights: true,
      tr: {
        form: "Blade-Stem · Blade Lights LED Şerit",
        noise: "ANC (5 Seviye), Ortam Sesi (5 Seviye + Ekstra Yüksek), Adaptif Mod",
        eq: "6 Donanım Ön Ayarı + 9-Bant Özel EQ (63 Hz – 16 kHz)",
        gesture: "Sap Sıkma, Kaydırarak Ses Ayarı, Çıkarınca Duraklatma",
        extra: "Blade Lights (Yanıp Sönen / Sabit / Soluklanan), Ses & Siren Algılama, Adaptif Ses",
        colors: "Silver, White (0x0154 – 0x0155)",
        caption: "Adaptif mod, 9-bant özel EQ, Siren Algılama ve Blade Lights kontrolü."
      },
      en: {
        form: "Blade-Stem · Blade Lights LED Strip",
        noise: "ANC (5-Step), Ambient (5-Step + Extra High), Adaptive Mode",
        eq: "6 Hardware Presets + 9-Band Custom EQ (63 Hz – 16 kHz)",
        gesture: "Stem Pinch, Swipe for Volume, Pause Media When Removed",
        extra: "Blade Lights (Blinking / Steady / Fade), Voice & Siren Detect, Adaptive Volume",
        colors: "Silver, White (0x0154 – 0x0155)",
        caption: "Adaptive mode, 9-band custom EQ, Siren Detect, and Blade Lights control."
      }
    },
    {
      id: "buds3",
      name: "Galaxy Buds3",
      short: "Buds3",
      code: "SM-R530",
      form: "bladeStem",
      bladeLights: false,
      tr: {
        form: "Blade-Stem · Dikey Şarj Kutusu",
        noise: "ANC (5 Seviye), Ortam Sesi (3 Seviye)",
        eq: "6 Donanım Ön Ayarı + 9-Bant Özel EQ (63 Hz – 16 kHz)",
        gesture: "Sap Sıkma, Kaydırarak Ses Ayarı, Çıkarınca Duraklatma",
        extra: "5 Seviyeli ANC Gücü, Tek Kulaklıkta ANC, Kulaklık Bul",
        colors: "Silver, White (0x014D – 0x014E)",
        caption: "Sap sıkma/kaydırma hareketleri, 5 kademeli ANC ve 9-bant özel EQ."
      },
      en: {
        form: "Blade-Stem · Vertical Charging Case",
        noise: "ANC (5-Step), Ambient (3-Step)",
        eq: "6 Hardware Presets + 9-Band Custom EQ (63 Hz – 16 kHz)",
        gesture: "Stem Pinch, Swipe for Volume, Pause Media When Removed",
        extra: "5-Step ANC Strength, One-Earbud ANC, Find My Earbuds",
        colors: "Silver, White (0x014D – 0x014E)",
        caption: "Pinch & swipe controls, 5-step ANC strength, and 9-band custom EQ."
      }
    },
    {
      id: "buds3FE",
      name: "Galaxy Buds3 FE",
      short: "Buds3 FE",
      code: "SM-R420",
      form: "bladeStem",
      bladeLights: false,
      tr: {
        form: "Blade-Stem · Dikey Şarj Kutusu",
        noise: "ANC (5 Seviye), Ortam Sesi (3 Seviye)",
        eq: "6 Donanım Ön Ayarı + 9-Bant Özel EQ (63 Hz – 16 kHz)",
        gesture: "Sap Sıkma, Kaydırarak Ses Ayarı, Çıkarınca Duraklatma",
        extra: "5 Seviyeli ANC Gücü, Tek Kulaklıkta ANC, Kulaklık Bul",
        colors: "Silver, White (0x015B – 0x015C)",
        caption: "Blade-Stem tasarım, 5 kademeli ANC ve 9-bant özel ekolayzer."
      },
      en: {
        form: "Blade-Stem · Vertical Charging Case",
        noise: "ANC (5-Step), Ambient (3-Step)",
        eq: "6 Hardware Presets + 9-Band Custom EQ (63 Hz – 16 kHz)",
        gesture: "Stem Pinch, Swipe for Volume, Pause Media When Removed",
        extra: "5-Step ANC Strength, One-Earbud ANC, Find My Earbuds",
        colors: "Silver, White (0x015B – 0x015C)",
        caption: "Blade-Stem form factor, 5-step ANC strength, and 9-band custom EQ."
      }
    },
    {
      id: "buds2Pro",
      name: "Galaxy Buds2 Pro",
      short: "Buds2 Pro",
      code: "SM-R510",
      form: "pebble",
      bladeLights: false,
      tr: {
        form: "Pebble · Kare Kapaklı Kutu",
        noise: "ANC, Ortam Sesi (3 Seviye + Ekstra Yüksek)",
        eq: "6 Donanım Ön Ayarı (Normal, Bass, Soft, Dynamic, Clear, Treble)",
        gesture: "Tek/Çift/Üçlü Dokunma, Basılı Tutma, Kenara Çift Dokunma Ses",
        extra: "Ses Algılama (5s / 10s / 15s), Aramada Ortam Sesi, Kulaklık Bul",
        colors: "Graphite, White, Bora Purple (0x0145 – 0x0148)",
        caption: "Ses Algılama, Ekstra Yüksek Ortam Sesi ve ayrıntılı dokunmatik kontrol."
      },
      en: {
        form: "Pebble · Square Clamshell Case",
        noise: "ANC, Ambient (3-Step + Extra High)",
        eq: "6 Hardware Presets (Normal, Bass, Soft, Dynamic, Clear, Treble)",
        gesture: "Single/Double/Triple Tap, Touch & Hold, Edge Double-Tap Volume",
        extra: "Voice Detect (5s / 10s / 15s), Ambient During Calls, Find My Earbuds",
        colors: "Graphite, White, Bora Purple (0x0145 – 0x0148)",
        caption: "Voice Detect, Extra High Ambient Sound, and per-gesture touch controls."
      }
    },
    {
      id: "buds2",
      name: "Galaxy Buds2",
      short: "Buds2",
      code: "SM-R177",
      form: "pebble",
      bladeLights: false,
      tr: {
        form: "Pebble · Kare Kapaklı Kutu",
        noise: "ANC, Ortam Sesi (3 Seviye)",
        eq: "6 Donanım Ön Ayarı",
        gesture: "Ayrıntılı Dokunma Kilidi, Basılı Tutma, Kenara Çift Dokunma Ses",
        extra: "Tek Kulaklıkta ANC, Aramada Ortam Sesi, Kulaklık Bul",
        colors: "White, Graphite, Olive, Lavender, Onyx, Grey (0x0139 – 0x0141)",
        caption: "Kompakt Pebble tasarım, ANC, 3 kademeli Ortam Sesi ve 6 EQ ön ayarı."
      },
      en: {
        form: "Pebble · Square Clamshell Case",
        noise: "ANC, Ambient (3-Step)",
        eq: "6 Hardware Presets",
        gesture: "Per-Gesture Touch Lock, Touch & Hold, Edge Double-Tap Volume",
        extra: "One-Earbud ANC, Ambient During Calls, Find My Earbuds",
        colors: "White, Graphite, Olive, Lavender, Onyx, Grey (0x0139 – 0x0141)",
        caption: "Compact Pebble design with ANC, 3-step Ambient Sound, and 6 EQ presets."
      }
    },
    {
      id: "budsFE",
      name: "Galaxy Buds FE",
      short: "Buds FE",
      code: "SM-R400N",
      form: "pebble",
      bladeLights: false,
      tr: {
        form: "Pebble · Kanatlı Ergonomik Gövde",
        noise: "ANC, Ortam Sesi (3 Seviye)",
        eq: "6 Donanım Ön Ayarı",
        gesture: "Ayrıntılı Dokunma Kilidi, Basılı Tutma, Kenara Çift Dokunma Ses",
        extra: "Tek Kulaklıkta ANC, Aramada Ortam Sesi, Kulaklık Bul",
        colors: "Graphite, White (0x014A – 0x014B)",
        caption: "ANC, 3 kademeli Ortam Sesi, 6 donanım EQ ve dokunmatik kontroller."
      },
      en: {
        form: "Pebble · Wingtip Ergonomic Fit",
        noise: "ANC, Ambient (3-Step)",
        eq: "6 Hardware Presets",
        gesture: "Per-Gesture Touch Lock, Touch & Hold, Edge Double-Tap Volume",
        extra: "One-Earbud ANC, Ambient During Calls, Find My Earbuds",
        colors: "Graphite, White (0x014A – 0x014B)",
        caption: "ANC, 3-step Ambient Sound, 6 hardware EQ presets, and touch controls."
      }
    },
    {
      id: "budsPro",
      name: "Galaxy Buds Pro",
      short: "Buds Pro",
      code: "SM-R190",
      form: "pebble",
      bladeLights: false,
      tr: {
        form: "Pebble · Kare Kapaklı Kutu",
        noise: "ANC (Düşük / Yüksek), Ortam Sesi (4 Seviye)",
        eq: "6 Donanım Ön Ayarı",
        gesture: "Ana Dokunma Kilidi, Basılı Tutma, Kenara Çift Dokunma Ses",
        extra: "Ses Algılama (5s / 10s / 15s), Aramada Ortam Sesi, Kulaklık Bul",
        colors: "Phantom Black, Phantom Silver, Phantom Violet, Phantom White (0x012A – 0x012D)",
        caption: "2 kademeli ANC gücü, 4 kademeli Ortam Sesi ve Ses Algılama."
      },
      en: {
        form: "Pebble · Square Clamshell Case",
        noise: "ANC (Low / High), Ambient (4-Step)",
        eq: "6 Hardware Presets",
        gesture: "Master Touch Lock, Touch & Hold, Edge Double-Tap Volume",
        extra: "Voice Detect (5s / 10s / 15s), Ambient During Calls, Find My Earbuds",
        colors: "Phantom Black, Phantom Silver, Phantom Violet, Phantom White (0x012A – 0x012D)",
        caption: "2-step ANC strength, 4-step Ambient Sound, and Voice Detect."
      }
    }
  ];

  // =========================================================================
  // 2. Localization Dictionary (TR default + EN)
  // =========================================================================
  const STRINGS = {
    tr: {
      title: "Galaxy Buds Control — iOS, macOS & Windows için Beyaz & Kara Denetleyici",
      skip: "İçeriğe geç",
      navModels: "Modeller",
      navInstall: "İndir",
      navMatrix: "Uyumluluk",
      navProtocol: "Protokol",
      switchToBlack: "Kara",
      switchToWhite: "Beyaz",
      heroEyebrow: "iOS · macOS · Windows · RFCOMM & BLE · Açık Kaynak",
      heroTitle: "Galaxy Buds.<br>iPhone, Mac ve Windows için.",
      heroLead: "Samsung Galaxy Buds 2, 3, 4, FE, Core ve tüm Pro sürümleri için saf Beyaz ve saf Siyah yerel iOS, macOS ve Windows denetleyici. Kutusuz, reklamsız, tamamen ücretsiz.",
      downloadIpa: "iOS IPA (v2.5)",
      downloadMac: "macOS DMG",
      downloadWin: "Windows EXE",
      addAltstore: "AltStore'a Ekle",
      sourceCode: "Kaynak Kodu",
      modelsLabel: "10 MODEL · 3 PLATFORM",
      modelsTitle: "Buds 2, 3, 4 ve tüm Pro sürümleri.",
      specCode: "Model Kodu",
      specForm: "Kasa ve Gövde",
      specNoise: "Gürültü Kontrolü",
      specEq: "Ekolayzer",
      specGesture: "Kontrol Hareketleri",
      specExtra: "Öne Çıkanlar",
      specColors: "Algılanan Renk Kimlikleri",
      designLabel: "TASARIM İLKESİ",
      designTitle: "Kutu yok. Renk karmaşası yok.<br>Ya Beyaz, ya Kara.",
      p1Title: "Sadece Beyaz ve Kara",
      p1Body: "Mavi, yeşil, mor tema veya vurgu rengi özelleştirmesi yok. iOS, macOS, Windows uygulamaları ve bu site yalnızca saf Beyaz (#FFFFFF) ve saf Siyah (#000000) modlarında çalışır.",
      p2Title: "Sıfır Kutu, İnce Ayırıcılar",
      p2Body: "Panel kartları ve köşeli kutular yerine geniş boşluk, 1 piksel saç teli ayırıcılar, büyük tipografi ve tam genişlikli yerel kontroller.",
      p3Title: "Canlı Bağlantı Ekranı",
      p3Body: "Kapağı açtığınızda yay fiziğiyle açılan alt sayfa; Pebble veya Blade-Stem çizimi, Sol/Sağ/Kutu pili, Bluetooth sinyali ve bağlandığında akıcı ANC kontrolleri.",
      p4Title: "Masaüstünde Tam RFCOMM + BLE",
      p4Body: "macOS (IOBluetooth + CoreBluetooth) ve Windows (WinRT RFCOMM + BLE) sürümleri, tüm 10 modelde tam çift yönlü canlı senkronizasyon, Menü Çubuğu ve Sistem Tepsisi sunar.",
      installLabel: "ÜCRETSİZ İNDİRME & KURULUM",
      installTitle: "iOS (IPA / AltStore), macOS (DMG) ve Windows (EXE).",
      sourceUrlLabel: "ALTSTORE / SIDESTORE / FEATHER KAYNAK ADRESİ",
      copyBtn: "Kopyala",
      copyAria: "AltStore kaynak adresini kopyala",
      copied: "Kopyalandı",
      copyFailed: "Kopyalanamadı",
      step1Title: "iPhone · AltStore, SideStore, Feather veya IPA",
      step1Body: "AltStore, SideStore veya Feather'da Sources → + ekranına yukarıdaki adresi yapıştırın ya da v2.5 imzasız .ipa dosyasını doğrudan indirip yükleyin.",
      step2Title: "macOS · Evrensel DMG (Apple Silicon & Intel)",
      step2Body: "GalaxyBudsControl-macOS.dmg dosyasını indirip Uygulamalar klasörüne sürükleyin. IOBluetooth RFCOMM/SPP ve CoreBluetooth BLE ile 10 modelin tamamında canlı çift yönlü senkronizasyon ve Menü Çubuğu kontrolü sunar.",
      step3Title: "Windows 10 / 11 · Tek Dosya Taşınabilir EXE",
      step3Body: "GalaxyBudsControl-Windows-x64.exe dosyasını indirip doğrudan çalıştırın (ek kurulum gerekmez). WinRT RFCOMM/SPP + BLE ile tüm 10 Galaxy Buds modelini Sistem Tepsisi'nden ve ana pencereden yönetin.",
      matrixLabel: "DONANIM MATRİSİ",
      matrixTitle: "Tüm desteklenen sürümler.",
      matrixCaption: "Samsung Galaxy Buds model uyumluluk tablosu",
      colModel: "Model",
      colCode: "Kod",
      colForm: "Form",
      colNoise: "Gürültü Kontrolü",
      colEq: "Ekolayzer",
      colSpecial: "Özel Özellikler",
      protoLabel: "TEKNİK ŞEFFAFLIK",
      protoTitle: "RFCOMM/SPP ve doğrudan BLE protokolü.",
      protoPipeTitle: "Samsung RFCOMM/SPP & BLE GATT",
      protoPipeBody: "macOS ve Windows sürümleri Bluetooth Classic RFCOMM/SPP (2E73A4AD & 00001101) ile 10 modelin tamamında çift yönlü canlı durum (0x60/0x61) ve kontrol sağlar; iOS ve BLE modunda A7A473E9/A7A48311 hattı kullanılır.",
      protoTelTitle: "Canlı Pil, Yazılım ve RSSI",
      protoTelBody: "Sol, Sağ ve Kutu pil yüzdeleri RFCOMM 0x60/0x61 paketlerinden, Bluetooth Battery Service (0x180F) ve Samsung Easy Setup BLE yayınlarından (0x0075); firmware bilgisi 0x63 ve DIS (0x180A) üzerinden okunur.",
      protoLimitTitle: "iOS vs Masaüstü Farkı",
      protoLimitBody: "Apple iOS'ta RFCOMM/SPP kanallarını yalnızca MFi aksesuarlara açtığı için Buds2, Buds FE ve Buds3 FE modellerinde tam kontrol yalnızca macOS ve Windows sürümlerinde çalışır; iOS'ta bu modellerde canlı yayın pili okunur.",
      protoExcludedTitle: "Kapsam Dışı Olanlar",
      protoExcludedBody: "Kablosuz yazılım güncellemesi (FOTA) ve Samsung Seamless Codec (SSC), kapalı Samsung hatlarına bağlı olduğu için bilinçli olarak hariç tutulmuştur.",
      releases: "Sürümler",
      disclaimer: "Bağımsız ve açık kaynaklı bir projedir. Samsung Electronics, Apple Inc. veya Microsoft ile hiçbir bağlantısı yoktur."
    },
    en: {
      title: "Galaxy Buds Control — White & Black Controller for iOS, macOS & Windows",
      skip: "Skip to content",
      navModels: "Models",
      navInstall: "Download",
      navMatrix: "Compatibility",
      navProtocol: "Protocol",
      switchToBlack: "Black",
      switchToWhite: "White",
      heroEyebrow: "iOS · macOS · Windows · RFCOMM & BLE · Open Source",
      heroTitle: "Galaxy Buds.<br>For iPhone, Mac &amp; Windows.",
      heroLead: "A pure White and pure Black native controller for Samsung Galaxy Buds 2, 3, 4, FE, Core, and every Pro edition on iOS, macOS, and Windows. Zero boxes, zero ads, completely free.",
      downloadIpa: "iOS IPA (v2.5)",
      downloadMac: "macOS DMG",
      downloadWin: "Windows EXE",
      addAltstore: "Add to AltStore",
      sourceCode: "Source Code",
      modelsLabel: "10 MODELS · 3 PLATFORMS",
      modelsTitle: "Buds 2, 3, 4 and every Pro edition.",
      specCode: "Model Code",
      specForm: "Design & Case",
      specNoise: "Noise Control",
      specEq: "Equalizer",
      specGesture: "Gestures",
      specExtra: "Highlights",
      specColors: "Detected Finish IDs",
      designLabel: "DESIGN PHILOSOPHY",
      designTitle: "Zero boxes. Zero color clutter.<br>Only White or Black.",
      p1Title: "Strictly White & Black",
      p1Body: "No blue, green, purple, or custom accent themes. The iOS, macOS, and Windows apps and this website operate exclusively in pure White (#FFFFFF) and pure Black (#000000).",
      p2Title: "Zero Boxes, Hairline Structure",
      p2Body: "No dashboard card grids or rounded boxes — just generous whitespace, 1px hairline dividers, bold typography, and full-width native controls.",
      p3Title: "Live Connection Sheet",
      p3Body: "Open your case to reveal a spring-animated bottom sheet with Pebble or Blade-Stem artwork, Left/Right/Case battery levels, signal strength, and instant ANC controls.",
      p4Title: "Full Desktop RFCOMM + BLE",
      p4Body: "Native macOS (IOBluetooth + CoreBluetooth) and Windows (WinRT RFCOMM + BLE) apps deliver full bidirectional live hardware sync across all 10 models, plus Menu Bar & System Tray controls.",
      installLabel: "FREE DOWNLOAD & INSTALL",
      installTitle: "iOS (IPA / AltStore), macOS (DMG), and Windows (EXE).",
      sourceUrlLabel: "ALTSTORE / SIDESTORE / FEATHER SOURCE URL",
      copyBtn: "Copy",
      copyAria: "Copy AltStore source URL",
      copied: "Copied",
      copyFailed: "Copy failed",
      step1Title: "iPhone · AltStore, SideStore, Feather, or IPA",
      step1Body: "In AltStore, SideStore, or Feather, open Sources → + and paste the URL above, or download the unsigned v2.5 .ipa directly.",
      step2Title: "macOS · Universal DMG (Apple Silicon & Intel)",
      step2Body: "Download GalaxyBudsControl-macOS.dmg and drag to Applications. Combines IOBluetooth RFCOMM/SPP and CoreBluetooth BLE for full live sync across all 10 models plus a native Menu Bar popover.",
      step3Title: "Windows 10 / 11 · Single-File Portable EXE",
      step3Body: "Download and run GalaxyBudsControl-Windows-x64.exe directly (zero runtime install required). Native WinRT RFCOMM/SPP + BLE support for all 10 models with System Tray quick ANC controls.",
      matrixLabel: "HARDWARE MATRIX",
      matrixTitle: "Every supported edition.",
      matrixCaption: "Samsung Galaxy Buds model compatibility matrix",
      colModel: "Model",
      colCode: "Code",
      colForm: "Form",
      colNoise: "Noise Control",
      colEq: "Equalizer",
      colSpecial: "Highlights",
      protoLabel: "TECHNICAL TRANSPARENCY",
      protoTitle: "RFCOMM/SPP and direct BLE protocol.",
      protoPipeTitle: "Samsung RFCOMM/SPP & BLE GATT",
      protoPipeBody: "macOS and Windows connect via Bluetooth Classic RFCOMM/SPP (2E73A4AD & 00001101) for full bidirectional 0x60/0x61 state sync and controls across all 10 models; iOS and BLE mode use GATT A7A473E9/A7A48311.",
      protoTelTitle: "Live Battery, Firmware & RSSI",
      protoTelBody: "Left, Right, and Case battery levels come from RFCOMM 0x60/0x61 frames, Bluetooth Battery Service (0x180F), and Samsung 0x0075 advertisements; firmware strings come from 0x63 and DIS (0x180A).",
      protoLimitTitle: "iOS vs Desktop Boundary",
      protoLimitBody: "Because iOS restricts Classic RFCOMM/SPP to MFi hardware, Buds2, Buds FE, and Buds3 FE require the macOS or Windows app for full controls (iOS displays live broadcast battery for those models).",
      protoExcludedTitle: "Intentionally Excluded",
      protoExcludedBody: "Over-the-air firmware flashing (FOTA) and Samsung Seamless Codec (SSC) rely on proprietary pipelines and are intentionally omitted.",
      releases: "Releases",
      disclaimer: "Independent open-source project. Not affiliated with, endorsed by, or sponsored by Samsung Electronics, Apple Inc., or Microsoft."
    }
  };

  let currentLang = "tr";
  let activeModelId = MODELS[0].id;

  // =========================================================================
  // 3. Dark Mode Toggle (Modern Web Guidance — two-state with system revert)
  // =========================================================================
  const schemeMeta = document.querySelector('meta[name="color-scheme"]');
  const themeToggle = document.getElementById("theme-toggle");

  function getStoredScheme() {
    try {
      const val = localStorage.getItem("color-scheme");
      return val === "light" || val === "dark" ? val : null;
    } catch {
      return null;
    }
  }

  function getSystemScheme() {
    return window.matchMedia("(prefers-color-scheme: dark)").matches ? "dark" : "light";
  }

  function applySchemeMeta(stored) {
    if (schemeMeta) {
      schemeMeta.content = stored ?? "light dark";
    }
  }

  if (themeToggle) {
    themeToggle.addEventListener("click", () => {
      const rendered = getStoredScheme() ?? getSystemScheme();
      const target = rendered === "dark" ? "light" : "dark";
      const system = getSystemScheme();
      try {
        if (target === system) {
          localStorage.removeItem("color-scheme");
          applySchemeMeta(null);
        } else {
          localStorage.setItem("color-scheme", target);
          applySchemeMeta(target);
        }
      } catch {
        applySchemeMeta(target === system ? null : target);
      }
    });
  }

  window.addEventListener("storage", (event) => {
    if (event.key === "color-scheme") {
      applySchemeMeta(getStoredScheme());
    }
  });

  // =========================================================================
  // 4. Language Switcher & Model Explorer + Table Renderer
  // =========================================================================
  const stageVisual = document.getElementById("stage-visual");
  const stageModelName = document.getElementById("stage-model-name");
  const stageModelCode = document.getElementById("stage-model-code");
  const stageCaption = document.getElementById("stage-caption");
  const tabsContainer = document.getElementById("model-tabs");
  const tbody = document.getElementById("compat-tbody");

  const specEls = {
    code: document.getElementById("spec-code"),
    form: document.getElementById("spec-form"),
    noise: document.getElementById("spec-noise"),
    eq: document.getElementById("spec-eq"),
    gesture: document.getElementById("spec-gesture"),
    extra: document.getElementById("spec-extra"),
    colors: document.getElementById("spec-colors")
  };

  function selectModel(modelId) {
    const model = MODELS.find((m) => m.id === modelId) ?? MODELS[0];
    activeModelId = model.id;
    const copy = model[currentLang];

    if (stageVisual) {
      stageVisual.dataset.form = model.form;
      stageVisual.dataset.blade = model.bladeLights ? "true" : "false";
    }
    if (stageModelName) stageModelName.textContent = model.name;
    if (stageModelCode) stageModelCode.textContent = model.code;
    if (stageCaption) stageCaption.textContent = copy.caption;

    if (specEls.code) specEls.code.textContent = model.code;
    if (specEls.form) specEls.form.textContent = copy.form;
    if (specEls.noise) specEls.noise.textContent = copy.noise;
    if (specEls.eq) specEls.eq.textContent = copy.eq;
    if (specEls.gesture) specEls.gesture.textContent = copy.gesture;
    if (specEls.extra) specEls.extra.textContent = copy.extra;
    if (specEls.colors) specEls.colors.textContent = copy.colors;

    if (tabsContainer) {
      for (const btn of tabsContainer.querySelectorAll(".model-tab")) {
        const selected = btn.dataset.modelId === model.id;
        btn.setAttribute("aria-selected", selected ? "true" : "false");
        btn.tabIndex = selected ? 0 : -1;
      }
    }
  }

  function renderTabs() {
    if (!tabsContainer) return;
    tabsContainer.textContent = "";
    for (const model of MODELS) {
      const btn = document.createElement("button");
      btn.type = "button";
      btn.className = "model-tab";
      btn.role = "tab";
      btn.dataset.modelId = model.id;
      btn.textContent = model.short;
      btn.setAttribute("aria-selected", model.id === activeModelId ? "true" : "false");
      btn.tabIndex = model.id === activeModelId ? 0 : -1;
      btn.addEventListener("click", () => selectModel(model.id));
      tabsContainer.append(btn);
    }
  }

  if (tabsContainer) {
    tabsContainer.addEventListener("keydown", (event) => {
      if (event.key !== "ArrowRight" && event.key !== "ArrowLeft") return;
      const idx = MODELS.findIndex((m) => m.id === activeModelId);
      const nextIdx = event.key === "ArrowRight"
        ? (idx + 1) % MODELS.length
        : (idx - 1 + MODELS.length) % MODELS.length;
      event.preventDefault();
      selectModel(MODELS[nextIdx].id);
      const targetBtn = tabsContainer.querySelector(`[data-model-id="${MODELS[nextIdx].id}"]`);
      targetBtn?.focus();
    });
  }

  function renderTable() {
    if (!tbody) return;
    tbody.textContent = "";
    for (const model of MODELS) {
      const copy = model[currentLang];
      const tr = document.createElement("tr");

      const th = document.createElement("th");
      th.scope = "row";
      th.textContent = model.name;

      const cells = [
        model.code,
        model.form === "bladeStem" ? "Blade-Stem" : "Pebble",
        copy.noise,
        copy.eq,
        copy.extra
      ];

      tr.append(th);
      for (const value of cells) {
        const td = document.createElement("td");
        td.textContent = value;
        tr.append(td);
      }
      tbody.append(tr);
    }
  }

  function applyLanguage(lang) {
    currentLang = lang === "en" ? "en" : "tr";
    document.documentElement.lang = currentLang;
    const dict = STRINGS[currentLang];
    document.title = dict.title;

    for (const el of document.querySelectorAll("[data-i18n]")) {
      const key = el.getAttribute("data-i18n");
      if (key && dict[key]) {
        if (key === "heroTitle" || key === "designTitle") {
          el.innerHTML = dict[key];
        } else {
          el.textContent = dict[key];
        }
      }
    }

    for (const el of document.querySelectorAll("[data-i18n-aria]")) {
      const key = el.getAttribute("data-i18n-aria");
      if (key && dict[key]) {
        el.setAttribute("aria-label", dict[key]);
      }
    }

    selectModel(activeModelId);
    renderTable();

    try {
      localStorage.setItem("gbc-lang", currentLang);
    } catch {}
  }

  const langToggle = document.getElementById("lang-toggle");
  if (langToggle) {
    langToggle.addEventListener("click", () => {
      applyLanguage(currentLang === "tr" ? "en" : "tr");
    });
  }

  // =========================================================================
  // 5. Accessible Copy Button (Modern Web Guidance copy-button pattern)
  // =========================================================================
  const timers = new WeakMap();
  let lastMessage = "";

  function legacyCopy(text) {
    const previousFocus = document.activeElement;
    const field = Object.assign(document.createElement("textarea"), { value: text });
    field.setAttribute("readonly", "");
    field.style.cssText = "position:fixed;inset-block-start:0;opacity:0";
    document.body.append(field);
    field.select();
    try {
      return document.execCommand("copy");
    } finally {
      field.remove();
      if (previousFocus && typeof previousFocus.focus === "function") {
        previousFocus.focus({ preventScroll: true });
      }
    }
  }

  function reportCopy(button, ok) {
    const tip = button.nextElementSibling;
    if (!tip) return;
    clearTimeout(timers.get(button));
    button.removeAttribute("data-copied");
    button.removeAttribute("data-failed");

    const dict = STRINGS[currentLang];
    let message = ok ? dict.copied : dict.copyFailed;
    if (message === lastMessage) message += "\u00A0";
    lastMessage = message;

    tip.textContent = "";
    void button.offsetWidth;
    button.setAttribute(ok ? "data-copied" : "data-failed", "");
    requestAnimationFrame(() => {
      tip.textContent = message;
    });

    timers.set(
      button,
      setTimeout(() => {
        button.removeAttribute("data-copied");
        button.removeAttribute("data-failed");
        tip.textContent = "";
      }, 2000)
    );
  }

  async function performCopy(button, target) {
    const text = target.matches("input, textarea")
      ? target.value
      : target.innerText.trim();
    if (!text) return;
    try {
      await navigator.clipboard.writeText(text);
      reportCopy(button, true);
    } catch {
      if (legacyCopy(text)) {
        reportCopy(button, true);
      } else {
        reportCopy(button, false);
      }
    }
  }

  // Register strictly one path (native Invoker Commands OR fallback click listener)
  if ("CommandEvent" in window) {
    document.addEventListener(
      "command",
      (event) => {
        if (event.command && event.command.startsWith("--copy") && event.source && event.target) {
          performCopy(event.source, event.target);
        }
      },
      true
    );
  } else {
    document.addEventListener("click", (event) => {
      if (event.defaultPrevented) return;
      const button = event.target.closest('button[command^="--copy"]');
      if (!button) return;
      const targetId = button.getAttribute("commandfor");
      const target = targetId ? document.getElementById(targetId) : null;
      if (target) performCopy(button, target);
    });
  }

  // =========================================================================
  // 6. Boot
  // =========================================================================
  let savedLang = "tr";
  try {
    const stored = localStorage.getItem("gbc-lang");
    if (stored === "en" || stored === "tr") savedLang = stored;
  } catch {}

  renderTabs();
  applyLanguage(savedLang);
})();
