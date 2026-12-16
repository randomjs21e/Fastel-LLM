/// Azerbaijani-first UI copy.
///
/// Kept as plain Dart instead of ARB/`gen-l10n` because the vocabulary here is
/// domain-specific (fit verdicts, quant levels, memory budgets) and we want the
/// Azerbaijani and English wording reviewed side by side in one file.
library;

abstract class AppStrings {
  const AppStrings();

  String get localeCode;

  // Brand ------------------------------------------------------------------
  String get appName => 'Fastel';
  String get tagline;
  String get taglineShort;

  // Navigation -------------------------------------------------------------
  String get navChat;
  String get navModels;
  String get navSettings;

  // Chat -------------------------------------------------------------------
  String get newChat;
  String get inputHint;
  String get send;
  String get stop;
  String get chatEmptyTitle;
  String get chatEmptyBody;
  String get pickModel;
  String get noModelLoaded;
  String get assistantThinking;
  String get copy;
  String get copied;
  String get regenerate;

  // Metrics ----------------------------------------------------------------
  String get tokensPerSecond;
  String get firstToken;
  String get context;
  String get memory;
  String get hotExperts;
  String get benchmark;
  String get runBenchmark;
  String get benchmarkHint;

  // Catalog ----------------------------------------------------------------
  String get catalogTitle;
  String get catalogSearchHint;
  String get catalogAll;
  String get catalogRecommended;
  String get catalogInstalled;
  String get catalogDownload;
  String get catalogDownloading;
  String get catalogCancel;
  String get catalogRetry;
  String get catalogEmpty;
  String get catalogError;
  String get catalogShowExperimental;
  String get catalogWhy;
  String get catalogParams;
  String get catalogExpertWeights;
  String get catalogQuant;
  String get catalogLanguages;
  String get catalogLicense;

  // Fit verdicts -----------------------------------------------------------
  String get fitComfortable;
  String get fitGood;
  String get fitBorderline;
  String get fitUnsupported;
  String get fitUnknown;

  String fitExplanation({
    required String modelSize,
    required String neededRam,
    required String hotCache,
    required String freeStorage,
  });

  // Speed ------------------------------------------------------------------
  String get speedFast;
  String get speedOk;
  String get speedSlow;
  String get speedVerySlow;
  String speedEstimate(int min, int max);

  // Settings ---------------------------------------------------------------
  String get settingsTitle;
  String get settingsLanguage;
  String get settingsAppearance;
  String get settingsTheme;
  String get themeSystem;
  String get themeDark;
  String get themeLight;
  String get settingsPerformance;
  String get settingsThreads;
  String get settingsContext;
  String get settingsKvCache;
  String get settingsTemperature;
  String get settingsDevice;
  String get deviceRam;
  String deviceRamValue(String total, String available);
  String get deviceStorage;
  String get deviceCores;
  String get devicePageSize;
  String get deviceFeatures;
  String get deviceAndroid;
  String get settingsAbout;
  String get settingsVersion;
  String get settingsModelsPath;
  String get settingsOpenFolder;

  // Personas ---------------------------------------------------------------
  String get settingsPersonas;
  String get personaAdd;
  String get personaEmpty;
  String get personaName;
  String get personaPrompt;
  String get personaPromptHint;
  String get personaActive;
  String get personaDelete;
  String personaDeleteConfirm(String name);
  String get personaNameRequired;

  // Model detail -----------------------------------------------------------
  String get detailArchitecture;
  String get detailLayers;
  String get detailExperts;
  String get detailContextTrain;
  String get detailFileSize;
  String get detailDenseWeights;
  String get detailPlan;
  String get detailPlacement;
  String get detailFullResidency;
  String get detailStreaming;
  String get detailDelete;
  String get detailLoad;
  String get detailLoaded;

  // Capabilities / details -------------------------------------------------
  String get auto;
  String get onDevice;
  String get offline;
  String get manageModels;
  String get unload;
  String get installedModels;
  String get noInstalledModels;
  String get fitForDevice;
  String get whyThisFits;
  String get fitHowItWorks;
  String get downloadAndRun;
  String get experimentalHint;

  // Benchmark --------------------------------------------------------------
  String get benchmarkRunning;
  String get benchTtft;
  String get benchPrefill;
  String get benchDecode;
  String get benchPeakRam;
  String get benchHotHit;

  // Hugging Face access ----------------------------------------------------
  String get settingsAccess;
  String get settingsHfToken;
  String get hfTokenHint;
  String get hfTokenHelp;

  // About ------------------------------------------------------------------
  String get aboutEngine;
  String deleteModelConfirm(String name);

  // Common -----------------------------------------------------------------
  String get ok;
  String get cancel;
  String get close;
  String get delete;
  String get retry;
  String get loading;
  String get error;
  String get apply;

  String gb(String value);
  String mb(String value);
}

class StringsAz extends AppStrings {
  const StringsAz();

  @override
  String get localeCode => 'az';

  @override
  String get tagline => 'Sürət sənin cihazında.';
  @override
  String get taglineShort => 'Yerli LLM, tam sürət.';

  @override
  String get navChat => 'Söhbət';
  @override
  String get navModels => 'Modellər';
  @override
  String get navSettings => 'Ayarlar';

  @override
  String get newChat => 'Yeni söhbət';
  @override
  String get inputHint => 'Mesaj yazın…';
  @override
  String get send => 'Göndər';
  @override
  String get stop => 'Dayandır';
  @override
  String get chatEmptyTitle => 'Söhbətə başlayın';
  @override
  String get chatEmptyBody =>
      'Hər şey bu cihazda işləyir. İnternetə heç nə getmir.';
  @override
  String get pickModel => 'Model seç';
  @override
  String get noModelLoaded => 'Model yüklənməyib';
  @override
  String get assistantThinking => 'Düşünür…';
  @override
  String get copy => 'Kopyala';
  @override
  String get copied => 'Kopyalandı';
  @override
  String get regenerate => 'Yenidən yarat';

  @override
  String get tokensPerSecond => 'tok/s';
  @override
  String get firstToken => 'ilk token';
  @override
  String get context => 'kontekst';
  @override
  String get memory => 'yaddaş';
  @override
  String get hotExperts => 'isti ekspertlər';
  @override
  String get benchmark => 'Ölçmə';
  @override
  String get runBenchmark => 'Sürəti ölç';
  @override
  String get benchmarkHint =>
      'Qısa test modelin bu cihazda nə qədər sürətli işlədiyini göstərir.';

  @override
  String get catalogTitle => 'Model kitabxanası';
  @override
  String get catalogSearchHint => 'Hugging Face-də axtar…';
  @override
  String get catalogAll => 'Hamısı';
  @override
  String get catalogRecommended => 'Tövsiyə olunur';
  @override
  String get catalogInstalled => 'Quraşdırılıb';
  @override
  String get catalogDownload => 'Yüklə';
  @override
  String get catalogDownloading => 'Yüklənir…';
  @override
  String get catalogCancel => 'Ləğv et';
  @override
  String get catalogRetry => 'Yenidən cəhd et';
  @override
  String get catalogEmpty => 'Heç nə tapılmadı';
  @override
  String get catalogError => 'Kataloqu yükləmək mümkün olmadı';
  @override
  String get catalogShowExperimental => 'Eksperimental arxitekturaları göstər';
  @override
  String get catalogWhy => 'Nə üçün?';
  @override
  String get catalogParams => 'parametrlər';
  @override
  String get catalogExpertWeights => 'ekspert çəkiləri';
  @override
  String get catalogQuant => 'Kvantlaşdırma';
  @override
  String get catalogLanguages => 'Dillər';
  @override
  String get catalogLicense => 'Lisenziya';

  @override
  String get fitComfortable => 'Rahat işləyir';
  @override
  String get fitGood => 'Yaxşı işləyir';
  @override
  String get fitBorderline => 'Sərhəddədir';
  @override
  String get fitUnsupported => 'Bu cihazda işləməz';
  @override
  String get fitUnknown => 'Yoxlanılır…';

  @override
  String fitExplanation({
    required String modelSize,
    required String neededRam,
    required String hotCache,
    required String freeStorage,
  }) =>
      '$modelSize model · təxminən $neededRam RAM lazımdır · $hotCache keş · '
      '$freeStorage boş yer';

  @override
  String get speedFast => 'Sürətli';
  @override
  String get speedOk => 'Yaxşı';
  @override
  String get speedSlow => 'Yavaş';
  @override
  String get speedVerySlow => 'Çox yavaş';
  @override
  String speedEstimate(int min, int max) => '~$min–$max tok/s';

  @override
  String get settingsTitle => 'Ayarlar';
  @override
  String get settingsLanguage => 'Dil';
  @override
  String get settingsAppearance => 'Görünüş';
  @override
  String get settingsTheme => 'Tema';
  @override
  String get themeSystem => 'Sistem';
  @override
  String get themeDark => 'Tünd';
  @override
  String get themeLight => 'İşıqlı';
  @override
  String get settingsPerformance => 'Performans';
  @override
  String get settingsThreads => 'Mövzular';
  @override
  String get settingsContext => 'Kontekst pəncərəsi';
  @override
  String get settingsKvCache => 'KV keşi';
  @override
  String get settingsTemperature => 'Temperatur';
  @override
  String get settingsDevice => 'Cihaz';
  @override
  String get deviceRam => 'Yaddaş';
  @override
  String deviceRamValue(String total, String available) =>
      '$total (boş: $available)';
  @override
  String get deviceStorage => 'Boş yer';
  @override
  String get deviceCores => 'Nüvələr';
  @override
  String get devicePageSize => 'Səhifə ölçüsü';
  @override
  String get deviceFeatures => 'CPU imkanları';
  @override
  String get deviceAndroid => 'Android API';
  @override
  String get settingsAbout => 'Haqqında';
  @override
  String get settingsVersion => 'Versiya';
  @override
  String get settingsModelsPath => 'Modellər qovluğu';
  @override
  String get settingsOpenFolder => 'Qovluğu aç';

  @override
  String get settingsPersonas => 'Personalar';
  @override
  String get personaAdd => 'Persona əlavə et';
  @override
  String get personaEmpty => 'Hələ persona yoxdur. Bir rol yaradın.';
  @override
  String get personaName => 'Ad';
  @override
  String get personaPrompt => 'Sistem promptu';
  @override
  String get personaPromptHint => 'Bu rol necə davranmalıdır?';
  @override
  @override
  String get personaActive => 'Aktiv';
  @override
  String get personaDelete => 'Personanı sil';
  @override
  String personaDeleteConfirm(String name) =>
      '"$name" personasını silmək istəyirsiniz?';
  @override
  String get personaNameRequired => 'Ad boş ola bilməz';

  @override
  String get detailArchitecture => 'Arxitektura';
  @override
  String get detailLayers => 'Qatlar';
  @override
  String get detailExperts => 'Ekspertlər';
  @override
  String get detailContextTrain => 'Təlim konteksti';
  @override
  String get detailFileSize => 'Fayl ölçüsü';
  @override
  String get detailDenseWeights => 'Sıx çəkilər';
  @override
  String get detailPlan => 'Plan';
  @override
  String get detailPlacement => 'Yerləşdirmə';
  @override
  String get detailFullResidency => 'Tam yaddaşda';
  @override
  String get detailStreaming => 'Ekspert axını';
  @override
  String get detailDelete => 'Sil';
  @override
  String get detailLoad => 'Yüklə';
  @override
  String get detailLoaded => 'Yüklənib';

  @override
  String get auto => 'Avtomatik';
  @override
  String get onDevice => 'Cihazda';
  @override
  String get offline => 'Oflayn';
  @override
  String get manageModels => 'Modelləri idarə et';
  @override
  String get unload => 'Modeli boşalt';
  @override
  String get installedModels => 'Quraşdırılmış modellər';
  @override
  String get noInstalledModels => 'Hələ model yoxdur';
  @override
  String get fitForDevice => 'Bu cihaz üçün uyğunluq';
  @override
  String get whyThisFits => 'Necə hesablanır?';
  @override
  String get fitHowItWorks =>
      'Sıx çəkilər və KV keş həmişə yaddaşda qalır, ekspert çəkiləri isə '
      'lazım olduqca flash yaddaşdan axır. Buna görə model faylı RAM-dan böyük '
      'ola bilər.';
  @override
  String get downloadAndRun => 'Yüklə və işə sal';
  @override
  String get experimentalHint =>
      'Bu arxitekturalar hələ yoxlanılmayıb. Sürət zəmanəti yoxdur.';

  @override
  String get benchmarkRunning => 'Ölçülür…';
  @override
  String get benchTtft => 'İlk token';
  @override
  String get benchPrefill => 'Prompt emalı';
  @override
  String get benchDecode => 'Generasiya';
  @override
  String get benchPeakRam => 'Pik yaddaş';
  @override
  String get benchHotHit => 'Keş hiti';

  @override
  String get settingsAccess => 'Hugging Face girişi';
  @override
  String get settingsHfToken => 'Giriş tokeni';
  @override
  String get hfTokenHint => 'hf_...';
  @override
  String get hfTokenHelp =>
      'Gemma və Llama kimi qapalı modellər üçün Hugging Face tokeni lazımdır. '
      'Token yalnız bu cihazda saxlanılır.';

  @override
  String get aboutEngine =>
      'Mühərrik: llama.cpp + Fastel çoxqatlı ekspert axını. '
      'Hər şey cihazda işləyir.';
  @override
  String deleteModelConfirm(String name) => '"$name" cihazdan silinsin?';

  @override
  String get ok => 'Oldu';
  @override
  String get cancel => 'Ləğv et';
  @override
  String get close => 'Bağla';
  @override
  String get delete => 'Sil';
  @override
  String get retry => 'Yenidən';
  @override
  String get loading => 'Yüklənir…';
  @override
  String get error => 'Xəta';
  @override
  String get apply => 'Tətbiq et';

  @override
  String gb(String value) => '$value GB';
  @override
  String mb(String value) => '$value MB';
}

class StringsEn extends AppStrings {
  const StringsEn();

  @override
  String get localeCode => 'en';

  @override
  String get tagline => 'Speed, on your device.';
  @override
  String get taglineShort => 'Local LLM, full speed.';

  @override
  String get navChat => 'Chat';
  @override
  String get navModels => 'Models';
  @override
  String get navSettings => 'Settings';

  @override
  String get newChat => 'New chat';
  @override
  String get inputHint => 'Write a message…';
  @override
  String get send => 'Send';
  @override
  String get stop => 'Stop';
  @override
  String get chatEmptyTitle => 'Start a conversation';
  @override
  String get chatEmptyBody =>
      'Everything runs on this device. Nothing is uploaded.';
  @override
  String get pickModel => 'Pick a model';
  @override
  String get noModelLoaded => 'No model loaded';
  @override
  String get assistantThinking => 'Thinking…';
  @override
  String get copy => 'Copy';
  @override
  String get copied => 'Copied';
  @override
  String get regenerate => 'Regenerate';

  @override
  String get tokensPerSecond => 'tok/s';
  @override
  String get firstToken => 'first token';
  @override
  String get context => 'context';
  @override
  String get memory => 'memory';
  @override
  String get hotExperts => 'hot experts';
  @override
  String get benchmark => 'Benchmark';
  @override
  String get runBenchmark => 'Measure speed';
  @override
  String get benchmarkHint =>
      'A short run that shows how fast this model is on this device.';

  @override
  String get catalogTitle => 'Model library';
  @override
  String get catalogSearchHint => 'Search Hugging Face…';
  @override
  String get catalogAll => 'All';
  @override
  String get catalogRecommended => 'Recommended';
  @override
  String get catalogInstalled => 'Installed';
  @override
  String get catalogDownload => 'Download';
  @override
  String get catalogDownloading => 'Downloading…';
  @override
  String get catalogCancel => 'Cancel';
  @override
  String get catalogRetry => 'Retry';
  @override
  String get catalogEmpty => 'Nothing found';
  @override
  String get catalogError => 'Could not load the catalogue';
  @override
  String get catalogShowExperimental => 'Show experimental architectures';
  @override
  String get catalogWhy => 'Why?';
  @override
  String get catalogParams => 'parameters';
  @override
  String get catalogExpertWeights => 'expert weights';
  @override
  String get catalogQuant => 'Quantisation';
  @override
  String get catalogLanguages => 'Languages';
  @override
  String get catalogLicense => 'License';

  @override
  String get fitComfortable => 'Runs comfortably';
  @override
  String get fitGood => 'Runs well';
  @override
  String get fitBorderline => 'Borderline';
  @override
  String get fitUnsupported => 'Won\'t run on this device';
  @override
  String get fitUnknown => 'Checking…';

  @override
  String fitExplanation({
    required String modelSize,
    required String neededRam,
    required String hotCache,
    required String freeStorage,
  }) =>
      '$modelSize model · needs about $neededRam RAM · $hotCache cache · '
      '$freeStorage free';

  @override
  String get speedFast => 'Fast';
  @override
  String get speedOk => 'Good';
  @override
  String get speedSlow => 'Slow';
  @override
  String get speedVerySlow => 'Very slow';
  @override
  String speedEstimate(int min, int max) => '~$min–$max tok/s';

  @override
  String get settingsTitle => 'Settings';
  @override
  String get settingsLanguage => 'Language';
  @override
  String get settingsAppearance => 'Appearance';
  @override
  String get settingsTheme => 'Theme';
  @override
  String get themeSystem => 'System';
  @override
  String get themeDark => 'Dark';
  @override
  String get themeLight => 'Light';
  @override
  String get settingsPerformance => 'Performance';
  @override
  String get settingsThreads => 'Threads';
  @override
  String get settingsContext => 'Context window';
  @override
  String get settingsKvCache => 'KV cache';
  @override
  String get settingsTemperature => 'Temperature';
  @override
  String get settingsDevice => 'Device';
  @override
  String get deviceRam => 'RAM';
  @override
  String deviceRamValue(String total, String available) =>
      '$total (free: $available)';
  @override
  String get deviceStorage => 'Free storage';
  @override
  String get deviceCores => 'Cores';
  @override
  String get devicePageSize => 'Page size';
  @override
  String get deviceFeatures => 'CPU features';
  @override
  String get deviceAndroid => 'Android API';
  @override
  String get settingsAbout => 'About';
  @override
  String get settingsVersion => 'Version';
  @override
  String get settingsModelsPath => 'Models folder';
  @override
  String get settingsOpenFolder => 'Open folder';

  @override
  String get settingsPersonas => 'Personas';
  @override
  String get personaAdd => 'Add persona';
  @override
  String get personaEmpty => 'No personas yet. Create a role to get started.';
  @override
  String get personaName => 'Name';
  @override
  String get personaPrompt => 'System prompt';
  @override
  String get personaPromptHint => 'How should this role behave?';
  @override
  String get personaActive => 'Active';
  @override
  String get personaDelete => 'Delete persona';
  @override
  String personaDeleteConfirm(String name) =>
      'Delete persona "$name"?';
  @override
  String get personaNameRequired => 'Name cannot be empty';

  @override
  String get detailArchitecture => 'Architecture';
  @override
  String get detailLayers => 'Layers';
  @override
  String get detailExperts => 'Experts';
  @override
  String get detailContextTrain => 'Training context';
  @override
  String get detailFileSize => 'File size';
  @override
  String get detailDenseWeights => 'Dense weights';
  @override
  String get detailPlan => 'Plan';
  @override
  String get detailPlacement => 'Placement';
  @override
  String get detailFullResidency => 'Fully resident';
  @override
  String get detailStreaming => 'Expert streaming';
  @override
  String get detailDelete => 'Delete';
  @override
  String get detailLoad => 'Load';
  @override
  String get detailLoaded => 'Loaded';

  @override
  String get auto => 'Auto';
  @override
  String get onDevice => 'On-device';
  @override
  String get offline => 'Offline';
  @override
  String get manageModels => 'Manage models';
  @override
  String get unload => 'Unload model';
  @override
  String get installedModels => 'Installed models';
  @override
  String get noInstalledModels => 'No models yet';
  @override
  String get fitForDevice => 'Fit for this device';
  @override
  String get whyThisFits => 'How is this computed?';
  @override
  String get fitHowItWorks =>
      'Dense weights and the KV cache stay in RAM; expert weights stream from '
      'flash on demand. That is why the file can be larger than RAM.';
  @override
  String get downloadAndRun => 'Download and run';
  @override
  String get experimentalHint =>
      'These architectures are not validated yet. No speed guarantee.';

  @override
  String get benchmarkRunning => 'Measuring…';
  @override
  String get benchTtft => 'First token';
  @override
  String get benchPrefill => 'Prompt';
  @override
  String get benchDecode => 'Generation';
  @override
  String get benchPeakRam => 'Peak memory';
  @override
  String get benchHotHit => 'Cache hit';

  @override
  String get settingsAccess => 'Hugging Face access';
  @override
  String get settingsHfToken => 'Access token';
  @override
  String get hfTokenHint => 'hf_...';
  @override
  String get hfTokenHelp =>
      'Gated models such as Gemma and Llama need a Hugging Face token. '
      'The token is stored only on this device.';

  @override
  String get aboutEngine =>
      'Engine: llama.cpp + Fastel tiered expert streaming. '
      'Everything runs on device.';
  @override
  String deleteModelConfirm(String name) => 'Delete "$name" from this device?';

  @override
  String get ok => 'OK';
  @override
  String get cancel => 'Cancel';
  @override
  String get close => 'Close';
  @override
  String get delete => 'Delete';
  @override
  String get retry => 'Retry';
  @override
  String get loading => 'Loading…';
  @override
  String get error => 'Error';
  @override
  String get apply => 'Apply';

  @override
  String gb(String value) => '$value GB';
  @override
  String mb(String value) => '$value MB';
}
