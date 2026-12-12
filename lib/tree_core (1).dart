import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

const Map<String, String> kWikiHeaders = {
  'User-Agent': 'WorldTreesApp/2.3 (Mobile Tree Encyclopedia)',
  'Accept': 'application/json',
};

const String kGbifBackboneKey = 'd7dddbf4-2cf0-4f39-9b2a-bb099caae36c';
const Duration kApiTimeout = Duration(seconds: 15);
const String kScannerWorkerHost =
    'world-trees-scanner.kmanish86867.workers.dev';

int asInt(dynamic value, [int fallback = 0]) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

String _cleanModelLabel(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  if (trimmed.contains('-') && !trimmed.contains(' ')) {
    final parts = trimmed.split('-').where((p) => p.isNotEmpty).toList();
    if (parts.isNotEmpty) {
      parts[0] = parts[0][0].toUpperCase() + parts[0].substring(1);
      return parts.join(' ');
    }
  }
  return trimmed;
}

class AppLanguage {
  final String code;
  final String nativeName;
  final String englishName;
  final bool isRtl;

  const AppLanguage({
    required this.code,
    required this.nativeName,
    required this.englishName,
    this.isRtl = false,
  });
}

const List<AppLanguage> kSupportedLanguages = [
  AppLanguage(code: 'en', nativeName: 'English', englishName: 'English'),
  AppLanguage(code: 'zh', nativeName: '中文', englishName: 'Mandarin Chinese'),
  AppLanguage(code: 'hi', nativeName: 'हिन्दी', englishName: 'Hindi'),
  AppLanguage(code: 'es', nativeName: 'Español', englishName: 'Spanish'),
  AppLanguage(code: 'fr', nativeName: 'Français', englishName: 'French'),
  AppLanguage(code: 'ar', nativeName: 'العربية', englishName: 'Arabic', isRtl: true),
  AppLanguage(code: 'bn', nativeName: 'বাংলা', englishName: 'Bengali'),
  AppLanguage(code: 'pt', nativeName: 'Português', englishName: 'Portuguese'),
  AppLanguage(code: 'ru', nativeName: 'Русский', englishName: 'Russian'),
  AppLanguage(code: 'ur', nativeName: 'اردو', englishName: 'Urdu', isRtl: true),
];

class AppStrings {
  static final ValueNotifier<String> langNotifier = ValueNotifier<String>('en');
  static const String _prefKey = 'selected_app_language_v1';

  static String get code => langNotifier.value;

  static AppLanguage get current => kSupportedLanguages.firstWhere(
        (l) => l.code == code,
        orElse: () => kSupportedLanguages.first,
      );

  static Future<void> loadSavedLanguage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKey);
      if (saved != null && kSupportedLanguages.any((l) => l.code == saved)) {
        langNotifier.value = saved;
      }
    } catch (_) {}
  }

  static Future<void> setLanguage(String newCode) async {
    langNotifier.value = newCode;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, newCode);
    } catch (_) {}
  }

  static String t(String key) {
    final map = _translations[code] ?? _translations['en']!;
    return map[key] ?? _translations['en']![key] ?? key;
  }

  static const Map<String, Map<String, String>> _translations = {
    'en': {
      'app_title': 'World Trees',
      'explore': 'Explore Trees',
      'saved': 'Saved Offline',
      'live_scan': 'Live Scan',
      'choose_language': 'Choose Language',
      'search_offline_hint': 'Search offline trees (name, family, genus)...',
      'search_wiki_hint': 'Search world encyclopedia (online)...',
      'search_gbif_hint': 'Search global scientific species (GBIF)...',
      'mode_offline': 'Offline DB',
      'mode_wiki': 'Online Wiki',
      'mode_gbif': 'Scientific (GBIF)',
      'offline_ready_prefix': 'Offline Trees Ready',
      'loading_offline_db': 'Loading offline tree encyclopedia...',
      'no_results': 'No matching trees found. Try another name or use Live Scan.',
      'saved_empty': 'No saved trees yet.\nOpen any tree and tap Bookmark to save it offline.',
      'saved_toast': 'Saved for offline reading',
      'removed_toast': 'Removed from Saved Offline',
      'quick_facts': 'Quick Tree Facts (Offline)',
      'taxonomy': 'Botanical Classification',
      'about_tree': 'About this Tree',
      'kingdom': 'Kingdom',
      'order': 'Order',
      'family': 'Family',
      'genus': 'Genus',
      'region': 'Region',
      'height': 'Height',
      'lifespan': 'Lifespan',
      'uses': 'Uses',
      'native_prefix': 'Native',
      'live_offline_badge': 'LIVE OFFLINE SCAN',
      'paused_badge': 'PAUSED — TAP PLAY',
      'ai_deep_scan': 'AI Deep Scan (Global)',
      'gallery': 'Gallery',
      'scanner_starting': 'Starting live camera & offline AI model...',
      'scanner_ready': 'Point camera at any leaf, bark, flower, or tree — scanning live offline',
      'scanner_live_found': 'Live Offline AI — tap any match for full details',
      'scanner_boosting': 'Scanning with Gemini Global AI...',
      'scanner_gemini_done': 'Gemini Global AI result — tap for full details',
      'scanner_offline_fallback': 'Offline mode — showing Offline AI result',
      'offline_notice': 'Offline mode active: showing local tree encyclopedia.',
    },
    'zh': {
      'app_title': '世界树木百科',
      'explore': '探索树木',
      'saved': '离线收藏',
      'live_scan': '实时扫描',
      'choose_language': '选择语言',
      'search_offline_hint': '搜索离线树木（名称、科、属）...',
      'search_wiki_hint': '搜索在线树木百科...',
      'search_gbif_hint': '搜索全球植物学名 (GBIF)...',
      'mode_offline': '离线库',
      'mode_wiki': '在线百科',
      'mode_gbif': '学名 (GBIF)',
      'offline_ready_prefix': '已加载离线树木',
      'loading_offline_db': '正在加载离线树木数据库...',
      'no_results': '未找到匹配的树木，请尝试其他名称或使用实时扫描。',
      'saved_empty': '暂无离线收藏。\n打开任意树木页面并点击书签即可离线保存。',
      'saved_toast': '已保存到离线收藏',
      'removed_toast': '已从离线收藏移除',
      'quick_facts': '树木速览（离线）',
      'taxonomy': '植物分类',
      'about_tree': '关于此树',
      'kingdom': '界',
      'order': '目',
      'family': '科',
      'genus': '属',
      'region': '分布区',
      'height': '树高',
      'lifespan': '寿命',
      'uses': '用途',
      'native_prefix': '产地',
      'live_offline_badge': '实时离线识别',
      'paused_badge': '已暂停 — 点击继续',
      'ai_deep_scan': 'AI深度识别 (全球)',
      'gallery': '相册',
      'scanner_starting': '正在启动相机与离线AI模型...',
      'scanner_ready': '将相机对准树叶、树皮或花朵，自动离线实时识别',
      'scanner_live_found': '离线AI实时识别 — 点击查看详情',
      'scanner_boosting': '正在使用 Gemini AI 全球识别...',
      'scanner_gemini_done': 'Gemini AI 识别结果 — 点击查看详情',
      'scanner_offline_fallback': '当前离线 — 显示离线AI识别结果',
      'offline_notice': '离线模式：正在显示本地离线树木百科。',
    },
    'hi': {
      'app_title': 'वर्ल्ड ट्रीज़',
      'explore': 'पेड़ खोजें',
      'saved': 'ऑफ़लाइन सेव',
      'live_scan': 'लाइव स्कैन',
      'choose_language': 'भाषा चुनें',
      'search_offline_hint': 'ऑफ़लाइन पेड़ खोजें (नाम, फ़ैमिली, जीनस)...',
      'search_wiki_hint': 'ऑनलाइन विकिपीडिया में पेड़ खोजें...',
      'search_gbif_hint': 'वैज्ञानिक नाम से खोजें (GBIF)...',
      'mode_offline': 'ऑफ़लाइन डेटा',
      'mode_wiki': 'ऑनलाइन विकी',
      'mode_gbif': 'वैज्ञानिक (GBIF)',
      'offline_ready_prefix': 'ऑफ़लाइन पेड़ उपलब्ध',
      'loading_offline_db': 'ऑफ़लाइन पेड़ डेटाबेस लोड हो रहा है...',
      'no_results': 'कोई पेड़ नहीं मिला। दूसरा नाम आज़माएँ या लाइव स्कैन करें।',
      'saved_empty': 'अभी कोई पेड़ सेव नहीं है।\nकिसी भी पेड़ को खोलकर बुकमार्क दबाएँ।',
      'saved_toast': 'ऑफ़लाइन पढ़ने के लिए सेव हो गया',
      'removed_toast': 'सेव सूची से हटाया गया',
      'quick_facts': 'मुख्य जानकारी (ऑफ़लाइन)',
      'taxonomy': 'वनस्पति वर्गीकरण',
      'about_tree': 'इस पेड़ के बारे में',
      'kingdom': 'जगत',
      'order': 'गण',
      'family': 'कुल',
      'genus': 'वंश',
      'region': 'मूल क्षेत्र',
      'height': 'ऊँचाई',
      'lifespan': 'आयु',
      'uses': 'उपयोग',
      'native_prefix': 'मूल क्षेत्र',
      'live_offline_badge': 'लाइव ऑफ़लाइन स्कैन',
      'paused_badge': 'रुका हुआ — प्ले दबाएँ',
      'ai_deep_scan': 'AI डीप स्कैन (ग्लोबल)',
      'gallery': 'गैलरी',
      'scanner_starting': 'लाइव कैमरा और ऑफ़लाइन AI शुरू हो रहा है...',
      'scanner_ready': 'कैमरा पत्ती, छाल, फूल या पेड़ पर रखें — लाइव ऑफ़लाइन स्कैन चालू है',
      'scanner_live_found': 'लाइव ऑफ़लाइन AI — पूरी जानकारी के लिए टैप करें',
      'scanner_boosting': 'Gemini ग्लोबल AI से पहचान हो रही है...',
      'scanner_gemini_done': 'Gemini AI परिणाम — पूरी जानकारी के लिए टैप करें',
      'scanner_offline_fallback': 'ऑफ़लाइन मोड — ऑफ़लाइन AI परिणाम दिख रहा है',
      'offline_notice': 'ऑफ़लाइन मोड: लोकल ऑफ़लाइन ट्री डेटाबेस से परिणाम दिख रहे हैं।',
    },
    'es': {
      'app_title': 'Árboles del Mundo',
      'explore': 'Explorar',
      'saved': 'Guardados',
      'live_scan': 'Escáner',
      'choose_language': 'Elegir idioma',
      'search_offline_hint': 'Buscar árboles sin conexión...',
      'search_wiki_hint': 'Buscar en la enciclopedia en línea...',
      'search_gbif_hint': 'Buscar especies científicas (GBIF)...',
      'mode_offline': 'Base Offline',
      'mode_wiki': 'Wiki Online',
      'mode_gbif': 'Científico (GBIF)',
      'offline_ready_prefix': 'Árboles sin conexión listos',
      'loading_offline_db': 'Cargando base de árboles sin conexión...',
      'no_results': 'No se encontraron árboles. Prueba otro nombre o usa el Escáner.',
      'saved_empty': 'Aún no hay árboles guardados.\nAbre cualquier árbol y pulsa el marcador.',
      'saved_toast': 'Guardado para lectura sin conexión',
      'removed_toast': 'Eliminado de Guardados',
      'quick_facts': 'Datos rápidos (Offline)',
      'taxonomy': 'Clasificación Botánica',
      'about_tree': 'Acerca de este árbol',
      'kingdom': 'Reino',
      'order': 'Orden',
      'family': 'Familia',
      'genus': 'Género',
      'region': 'Región',
      'height': 'Altura',
      'lifespan': 'Vida útil',
      'uses': 'Usos',
      'native_prefix': 'Nativo',
      'live_offline_badge': 'ESCÁNER OFFLINE EN VIVO',
      'paused_badge': 'PAUSADO — PULSA PLAY',
      'ai_deep_scan': 'Escaneo IA Global',
      'gallery': 'Galería',
      'scanner_starting': 'Iniciando cámara e IA sin conexión...',
      'scanner_ready': 'Apunta la cámara a una hoja, corteza o árbol — escaneando sin conexión',
      'scanner_live_found': 'IA Offline en vivo — toca para ver detalles',
      'scanner_boosting': 'Analizando con Gemini IA Global...',
      'scanner_gemini_done': 'Resultado Gemini IA — toca para ver detalles',
      'scanner_offline_fallback': 'Sin conexión — mostrando resultado de IA offline',
      'offline_notice': 'Modo sin conexión: mostrando la enciclopedia local.',
    },
    'fr': {
      'app_title': 'Arbres du Monde',
      'explore': 'Explorer',
      'saved': 'Hors ligne',
      'live_scan': 'Scanner',
      'choose_language': 'Choisir la langue',
      'search_offline_hint': 'Rechercher des arbres hors ligne...',
      'search_wiki_hint': 'Rechercher dans l’encyclopédie en ligne...',
      'search_gbif_hint': 'Rechercher des espèces scientifiques (GBIF)...',
      'mode_offline': 'Base Hors ligne',
      'mode_wiki': 'Wiki En ligne',
      'mode_gbif': 'Scientifique (GBIF)',
      'offline_ready_prefix': 'Arbres hors ligne prêts',
      'loading_offline_db': 'Chargement de la base hors ligne...',
      'no_results': 'Aucun arbre trouvé. Essayez un autre nom ou le Scanner.',
      'saved_empty': 'Aucun arbre enregistré.\nOuvrez un arbre et appuyez sur le signet.',
      'saved_toast': 'Enregistré hors ligne',
      'removed_toast': 'Retiré des favoris hors ligne',
      'quick_facts': 'Faits rapides (Hors ligne)',
      'taxonomy': 'Classification Botanique',
      'about_tree': 'À propos de cet arbre',
      'kingdom': 'Règne',
      'order': 'Ordre',
      'family': 'Famille',
      'genus': 'Genre',
      'region': 'Région',
      'height': 'Hauteur',
      'lifespan': 'Durée de vie',
      'uses': 'Usages',
      'native_prefix': 'Origine',
      'live_offline_badge': 'SCAN HORS LIGNE EN DIRECT',
      'paused_badge': 'EN PAUSE — REPRENDRE',
      'ai_deep_scan': 'Scan IA Global',
      'gallery': 'Galerie',
      'scanner_starting': 'Démarrage de la caméra et de l’IA hors ligne...',
      'scanner_ready': 'Pointez la caméra vers une feuille, une écorce ou un arbre',
      'scanner_live_found': 'IA Hors ligne — appuyez pour les détails',
      'scanner_boosting': 'Analyse avec Gemini IA Global...',
      'scanner_gemini_done': 'Résultat Gemini IA — appuyez pour les détails',
      'scanner_offline_fallback': 'Hors ligne — résultat de l’IA locale',
      'offline_notice': 'Mode hors ligne : encyclopédie locale affichée.',
    },
    'ar': {
      'app_title': 'أشجار العالم',
      'explore': 'استكشف',
      'saved': 'المحفوظات',
      'live_scan': 'مسح مباشر',
      'choose_language': 'اختر اللغة',
      'search_offline_hint': 'ابحث في الأشجار بدون إنترنت...',
      'search_wiki_hint': 'ابحث في الموسوعة عبر الإنترنت...',
      'search_gbif_hint': 'ابحث بالاسم العلمي (GBIF)...',
      'mode_offline': 'بدون إنترنت',
      'mode_wiki': 'ويكيبيديا',
      'mode_gbif': 'علمي (GBIF)',
      'offline_ready_prefix': 'شجرة متاحة بدون إنترنت',
      'loading_offline_db': 'جاري تحميل قاعدة الأشجار...',
      'no_results': 'لم يتم العثور على نتائج. جرّب اسماً آخر أو المسح المباشر.',
      'saved_empty': 'لا توجد أشجار محفوظة بعد.\nافتح أي شجرة واضغط على الحفظ.',
      'saved_toast': 'تم الحفظ للقراءة بدون إنترنت',
      'removed_toast': 'تمت الإزالة من المحفوظات',
      'quick_facts': 'حقائق سريعة (بدون إنترنت)',
      'taxonomy': 'التصنيف النباتي',
      'about_tree': 'حول هذه الشجرة',
      'kingdom': 'المملكة',
      'order': 'الرتبة',
      'family': 'الفصيلة',
      'genus': 'الجنس',
      'region': 'الموطن',
      'height': 'الارتفاع',
      'lifespan': 'العمر',
      'uses': 'الاستخدامات',
      'native_prefix': 'الموطن',
      'live_offline_badge': 'مسح مباشر بدون إنترنت',
      'paused_badge': 'متوقف — اضغط تشغيل',
      'ai_deep_scan': 'مسح ذكي عالمي',
      'gallery': 'المعرض',
      'scanner_starting': 'جاري تشغيل الكاميرا والذكاء الاصطناعي...',
      'scanner_ready': 'وجّه الكاميرا نحو ورقة أو شجرة للتعرف عليها فوراً بدون إنترنت',
      'scanner_live_found': 'ذكاء اصطناعي محلي — اضغط للتفاصيل',
      'scanner_boosting': 'جاري التحليل عبر Gemini AI...',
      'scanner_gemini_done': 'نتيجة Gemini AI — اضغط للتفاصيل',
      'scanner_offline_fallback': 'وضع عدم الاتصال — عرض نتيجة الذكاء المحلي',
      'offline_notice': 'وضع عدم الاتصال: عرض موسوعة الأشجار المحلية.',
    },
    'bn': {
      'app_title': 'ওয়ার্ল্ড ট্রিজ',
      'explore': 'গাছ খুঁজুন',
      'saved': 'অফলাইন সেভ',
      'live_scan': 'লাইভ স্ক্যান',
      'choose_language': 'ভাষা নির্বাচন করুন',
      'search_offline_hint': 'অফলাইন গাছ খুঁজুন (নাম, পরিবার, গণ)...',
      'search_wiki_hint': 'অনলাইন উইকিপিডিয়ায় গাছ খুঁজুন...',
      'search_gbif_hint': 'বৈজ্ঞানিক নামে খুঁজুন (GBIF)...',
      'mode_offline': 'অফলাইন ডেটা',
      'mode_wiki': 'অনলাইন উইকি',
      'mode_gbif': 'বৈজ্ঞানিক (GBIF)',
      'offline_ready_prefix': 'টি অফলাইন গাছ প্রস্তুত',
      'loading_offline_db': 'অফলাইন গাছের ডেটাবেস লোড হচ্ছে...',
      'no_results': 'কোনো গাছ পাওয়া যায়নি। অন্য নাম চেষ্টা করুন বা লাইভ স্ক্যান করুন।',
      'saved_empty': 'এখনো কোনো গাছ সেভ করা হয়নি।\nযেকোনো গাছ খুলে বুকমার্কে ট্যাপ করুন।',
      'saved_toast': 'অফলাইনে পড়ার জন্য সেভ হয়েছে',
      'removed_toast': 'অফলাইন তালিকা থেকে সরানো হয়েছে',
      'quick_facts': 'সংক্ষিপ্ত তথ্য (অফলাইন)',
      'taxonomy': 'উদ্ভিদ শ্রেণিবিন্যাস',
      'about_tree': 'এই গাছ সম্পর্কে',
      'kingdom': 'জগৎ',
      'order': 'বর্গ',
      'family': 'পরিবার',
      'genus': 'গণ',
      'region': 'আদি অঞ্চল',
      'height': 'উচ্চতা',
      'lifespan': 'আয়ুষ্কাল',
      'uses': 'ব্যবহার',
      'native_prefix': 'আদি নিবাস',
      'live_offline_badge': 'লাইভ অফলাইন স্ক্যান',
      'paused_badge': 'বিরতি — প্লে ট্যাপ করুন',
      'ai_deep_scan': 'AI ডিপ স্ক্যান (গ্লোবাল)',
      'gallery': 'গ্যালারি',
      'scanner_starting': 'ক্যামেরা ও অফলাইন AI চালু হচ্ছে...',
      'scanner_ready': 'পাতা, ফুল, ছাল বা গাছের দিকে ক্যামেরা ধরুন — অফলাইনে লাইভ স্ক্যান চলছে',
      'scanner_live_found': 'লাইভ অফলাইন AI — বিস্তারিত জানতে ট্যাপ করুন',
      'scanner_boosting': 'Gemini গ্লোবাল AI দিয়ে শনাক্ত করা হচ্ছে...',
      'scanner_gemini_done': 'Gemini AI ফলাফল — বিস্তারিত জানতে ট্যাপ করুন',
      'scanner_offline_fallback': 'অফলাইন মোড — অফলাইন AI ফলাফল দেখানো হচ্ছে',
      'offline_notice': 'অফলাইন মোড: স্থানীয় গাছের ডেটাবেস দেখানো হচ্ছে।',
    },
    'pt': {
      'app_title': 'Árvores do Mundo',
      'explore': 'Explorar',
      'saved': 'Salvos',
      'live_scan': 'Scanner',
      'choose_language': 'Escolher idioma',
      'search_offline_hint': 'Pesquisar árvores offline...',
      'search_wiki_hint': 'Pesquisar na enciclopédia online...',
      'search_gbif_hint': 'Pesquisar espécies científicas (GBIF)...',
      'mode_offline': 'Base Offline',
      'mode_wiki': 'Wiki Online',
      'mode_gbif': 'Científico (GBIF)',
      'offline_ready_prefix': 'Árvores offline prontas',
      'loading_offline_db': 'Carregando base offline de árvores...',
      'no_results': 'Nenhuma árvore encontrada. Tente outro nome ou o Scanner.',
      'saved_empty': 'Nenhuma árvore salva ainda.\nAbra uma árvore e toque no marcador.',
      'saved_toast': 'Salvo para leitura offline',
      'removed_toast': 'Removido dos salvos',
      'quick_facts': 'Fatos rápidos (Offline)',
      'taxonomy': 'Classificação Botânica',
      'about_tree': 'Sobre esta árvore',
      'kingdom': 'Reino',
      'order': 'Ordem',
      'family': 'Família',
      'genus': 'Gênero',
      'region': 'Região',
      'height': 'Altura',
      'lifespan': 'Vida útil',
      'uses': 'Usos',
      'native_prefix': 'Nativa',
      'live_offline_badge': 'SCAN OFFLINE AO VIVO',
      'paused_badge': 'PAUSADO — TOQUE PLAY',
      'ai_deep_scan': 'Scan IA Global',
      'gallery': 'Galeria',
      'scanner_starting': 'Iniciando câmera e IA offline...',
      'scanner_ready': 'Aponte a câmera para folha, casca ou árvore — escaneando offline',
      'scanner_live_found': 'IA Offline ao vivo — toque para detalhes',
      'scanner_boosting': 'Analisando com Gemini IA Global...',
      'scanner_gemini_done': 'Resultado Gemini IA — toque para detalhes',
      'scanner_offline_fallback': 'Modo offline — mostrando resultado da IA local',
      'offline_notice': 'Modo offline: exibindo enciclopédia local.',
    },
    'ru': {
      'app_title': 'Деревья мира',
      'explore': 'Деревья',
      'saved': 'Сохранённые',
      'live_scan': 'Сканер',
      'choose_language': 'Выберите язык',
      'search_offline_hint': 'Поиск офлайн-деревьев (название, семейство)...',
      'search_wiki_hint': 'Поиск в онлайн-энциклопедии...',
      'search_gbif_hint': 'Научные виды (GBIF)...',
      'mode_offline': 'Офлайн база',
      'mode_wiki': 'Онлайн Вики',
      'mode_gbif': 'Научные (GBIF)',
      'offline_ready_prefix': 'Деревьев доступно офлайн',
      'loading_offline_db': 'Загрузка офлайн-базы деревьев...',
      'no_results': 'Деревья не найдены. Попробуйте другое название или Сканер.',
      'saved_empty': 'Пока нет сохранённых деревьев.\nОткройте дерево и нажмите закладку.',
      'saved_toast': 'Сохранено для чтения офлайн',
      'removed_toast': 'Удалено из сохранённых',
      'quick_facts': 'Краткие факты (Офлайн)',
      'taxonomy': 'Ботаническая классификация',
      'about_tree': 'Об этом дереве',
      'kingdom': 'Царство',
      'order': 'Порядок',
      'family': 'Семейство',
      'genus': 'Род',
      'region': 'Регион',
      'height': 'Высота',
      'lifespan': 'Срок жизни',
      'uses': 'Применение',
      'native_prefix': 'Родина',
      'live_offline_badge': 'ОФЛАЙН СКАНЕР',
      'paused_badge': 'ПАУЗА — НАЖМИТЕ ПЛЕЙ',
      'ai_deep_scan': 'Глубокий ИИ (Онлайн)',
      'gallery': 'Галерея',
      'scanner_starting': 'Запуск камеры и офлайн ИИ...',
      'scanner_ready': 'Наведите камеру на лист, кору или дерево — офлайн-сканирование',
      'scanner_live_found': 'Офлайн ИИ — нажмите для подробностей',
      'scanner_boosting': 'Анализ через Gemini AI...',
      'scanner_gemini_done': 'Результат Gemini AI — нажмите для подробностей',
      'scanner_offline_fallback': 'Нет сети — показан результат офлайн ИИ',
      'offline_notice': 'Офлайн-режим: показана локальная база деревьев.',
    },
    'ur': {
      'app_title': 'دنیا کے درخت',
      'explore': 'درخت تلاش کریں',
      'saved': 'آف لائن محفوظ',
      'live_scan': 'لائیو اسکین',
      'choose_language': 'زبان منتخب کریں',
      'search_offline_hint': 'آف لائن درخت تلاش کریں...',
      'search_wiki_hint': 'آن لائن انسائیکلوپیڈیا میں تلاش کریں...',
      'search_gbif_hint': 'سائنسی نام سے تلاش کریں (GBIF)...',
      'mode_offline': 'آف لائن ڈیٹا',
      'mode_wiki': 'آن لائن ویکی',
      'mode_gbif': 'سائنسی (GBIF)',
      'offline_ready_prefix': 'آف لائن درخت دستیاب ہیں',
      'loading_offline_db': 'آف لائن درختوں کا ڈیٹا لوڈ ہو رہا ہے...',
      'no_results': 'کوئی درخت نہیں ملا۔ دوسرا نام آزمائیں یا لائیو اسکین کریں۔',
      'saved_empty': 'ابھی کوئی درخت محفوظ نہیں۔\nکسی بھی درخت کو کھول کر بک مارک دبائیں۔',
      'saved_toast': 'آف لائن پڑھنے کے لیے محفوظ ہو گیا',
      'removed_toast': 'محفوظ فہرست سے ہٹا دیا گیا',
      'quick_facts': 'اہم معلومات (آف لائن)',
      'taxonomy': 'نباتاتی درجہ بندی',
      'about_tree': 'اس درخت کے بارے میں',
      'kingdom': 'عالم',
      'order': 'رتبہ',
      'family': 'خاندان',
      'genus': 'جنس',
      'region': 'علاقہ',
      'height': 'اونچائی',
      'lifespan': 'عمر',
      'uses': 'استعمال',
      'native_prefix': 'آبائی علاقہ',
      'live_offline_badge': 'لائیو آف لائن اسکین',
      'paused_badge': 'رکا ہوا — پلے دبائیں',
      'ai_deep_scan': 'AI ڈیپ اسکین (عالمی)',
      'gallery': 'گیلری',
      'scanner_starting': 'کیمرہ اور آف لائن AI شروع ہو رہا ہے...',
      'scanner_ready': 'کیمرہ پتے، پھول، چھال یا درخت کی طرف رکھیں — آف لائن اسکین جاری ہے',
      'scanner_live_found': 'لائیو آف لائن AI — تفصیلات کے لیے ٹیپ کریں',
      'scanner_boosting': 'Gemini عالمی AI سے شناخت ہو رہی ہے...',
      'scanner_gemini_done': 'Gemini AI نتیجہ — تفصیلات کے لیے ٹیپ کریں',
      'scanner_offline_fallback': 'آف لائن موڈ — آف لائن AI نتیجہ دکھایا جا رہا ہے',
      'offline_notice': 'آف لائن موڈ: مقامی درختوں کا ڈیٹا دکھایا جا رہا ہے۔',
    },
  };
}

void showLanguagePickerSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) {
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                children: [
                  const Icon(Icons.language, color: Color(0xFF1B5E20)),
                  const SizedBox(width: 10),
                  Text(
                    AppStrings.t('choose_language'),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: kSupportedLanguages.length,
                itemBuilder: (_, index) {
                  final lang = kSupportedLanguages[index];
                  final selected = lang.code == AppStrings.code;
                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor: selected
                          ? const Color(0xFF1B5E20)
                          : Colors.green.shade50,
                      foregroundColor:
                          selected ? Colors.white : const Color(0xFF1B5E20),
                      child: Text(
                        lang.code.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    title: Text(
                      lang.nativeName,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(lang.englishName),
                    trailing: selected
                        ? const Icon(Icons.check_circle,
                            color: Color(0xFF1B5E20))
                        : null,
                    onTap: () async {
                      await AppStrings.setLanguage(lang.code);
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      );
    },
  );
}

class TreeItem {
  final String title;
  final String scientificName;
  final String subtitle;
  final String? region;
  final String? height;
  final String? lifespan;
  final String? uses;
  final String? offlineSummary;
  final String? imageUrl;
  final String? assetImage;
  final String? localImagePath;
  final String? family;
  final String? genus;
  final String? order;

  const TreeItem({
    required this.title,
    required this.scientificName,
    required this.subtitle,
    this.region,
    this.height,
    this.lifespan,
    this.uses,
    this.offlineSummary,
    this.imageUrl,
    this.assetImage,
    this.localImagePath,
    this.family,
    this.genus,
    this.order,
  });

  String get cacheKey =>
      (scientificName.isNotEmpty ? scientificName : title).toLowerCase().trim();

  TreeItem copyWith({
    String? imageUrl,
    String? assetImage,
    String? localImagePath,
  }) =>
      TreeItem(
        title: title,
        scientificName: scientificName,
        subtitle: subtitle,
        region: region,
        height: height,
        lifespan: lifespan,
        uses: uses,
        offlineSummary: offlineSummary,
        imageUrl: imageUrl ?? this.imageUrl,
        assetImage: assetImage ?? this.assetImage,
        localImagePath: localImagePath ?? this.localImagePath,
        family: family,
        genus: genus,
        order: order,
      );

  Map<String, dynamic> toJson() => {
        'title': title,
        'scientificName': scientificName,
        'subtitle': subtitle,
        'region': region,
        'height': height,
        'lifespan': lifespan,
        'uses': uses,
        'offlineSummary': offlineSummary,
        'imageUrl': imageUrl,
        'assetImage': assetImage,
        'localImagePath': localImagePath,
        'family': family,
        'genus': genus,
        'order': order,
      };

  factory TreeItem.fromJson(Map<String, dynamic> m) => TreeItem(
        title: m['title']?.toString() ?? 'Tree',
        scientificName: m['scientificName']?.toString() ?? '',
        subtitle: m['subtitle']?.toString() ?? '',
        region: m['region']?.toString(),
        height: m['height']?.toString(),
        lifespan: m['lifespan']?.toString(),
        uses: m['uses']?.toString(),
        offlineSummary: m['offlineSummary']?.toString(),
        imageUrl: m['imageUrl']?.toString(),
        assetImage: m['assetImage']?.toString(),
        localImagePath: m['localImagePath']?.toString(),
        family: m['family']?.toString(),
        genus: m['genus']?.toString(),
        order: m['order']?.toString(),
      );

  factory TreeItem.fromCompactAsset(Map<String, dynamic> m) {
    final title = m['t']?.toString() ?? '';
    final sci = m['s']?.toString() ?? title;
    final family = m['f']?.toString();
    final genus = m['g']?.toString();
    final order = m['o']?.toString();
    final desc = m['d']?.toString();
    final region = m['r']?.toString();
    final fallbackSub = [
      if (family != null && family.isNotEmpty) 'Family: $family',
      if (order != null && order.isNotEmpty) 'Order: $order',
      if (region != null && region.isNotEmpty) region,
    ].join(' • ');

    return TreeItem(
      title: title.isNotEmpty ? title : sci,
      scientificName: sci.isNotEmpty ? sci : title,
      subtitle: (desc != null && desc.isNotEmpty)
          ? desc
          : (fallbackSub.isNotEmpty ? fallbackSub : 'World tree species'),
      region: (region != null && region.isNotEmpty) ? region : null,
      height: m['h']?.toString(),
      lifespan: m['l']?.toString(),
      uses: m['u']?.toString(),
      offlineSummary: (desc != null && desc.isNotEmpty) ? desc : null,
      family: (family != null && family.isNotEmpty) ? family : null,
      genus: (genus != null && genus.isNotEmpty) ? genus : null,
      order: (order != null && order.isNotEmpty) ? order : null,
    );
  }
}

class OfflineTreeDatabase {
  static final List<TreeItem> _allTrees = [];
  static final Map<String, TreeItem> _byKey = {};
  static final Map<String, String> _assetImages = {};
  static bool _loaded = false;
  static Future<void>? _loadingFuture;

  static int get totalCount => _allTrees.length;
  static bool get isLoaded => _loaded;

  static String? findAssetImage(String name) =>
      _assetImages[name.toLowerCase().trim()];

  static Future<void> ensureLoaded() {
    if (_loaded) return Future.value();
    _loadingFuture ??= _loadInternal();
    return _loadingFuture!;
  }

  static Future<void> _loadInternal() async {
    _allTrees.clear();
    _byKey.clear();
    _assetImages.clear();

    try {
      final manifestRaw =
          await rootBundle.loadString('assets/images/trees/manifest.json');
      final decoded = json.decode(manifestRaw);
      if (decoded is Map) {
        decoded.forEach((k, v) {
          if (k != null && v != null) {
            _assetImages[k.toString().toLowerCase().trim()] = v.toString();
          }
        });
      }
    } catch (_) {}

    for (final item in _curatedOfflineTrees) {
      _addIfNew(item);
    }

    try {
      final byteData =
          await rootBundle.load('assets/data/offline_trees.json.gz');
      final compressed = byteData.buffer.asUint8List(
        byteData.offsetInBytes,
        byteData.lengthInBytes,
      );
      final decompressed = gzip.decode(compressed);
      final jsonStr = utf8.decode(decompressed);
      final decoded = json.decode(jsonStr);
      if (decoded is List) {
        for (final entry in decoded) {
          if (entry is Map) {
            final item =
                TreeItem.fromCompactAsset(Map<String, dynamic>.from(entry));
            _addIfNew(item);
          }
        }
      }
    } catch (_) {}

    _loaded = true;
  }

  static void _addIfNew(TreeItem item) {
    final k1 = item.scientificName.toLowerCase().trim();
    final k2 = item.title.toLowerCase().trim();
    if (k1.isEmpty && k2.isEmpty) return;
    if ((k1.isNotEmpty && _byKey.containsKey(k1)) ||
        (k2.isNotEmpty && _byKey.containsKey(k2))) {
      return;
    }
    final bundled = item.assetImage ?? _assetImages[k1] ?? _assetImages[k2];
    final enriched =
        bundled != null ? item.copyWith(assetImage: bundled) : item;
    _allTrees.add(enriched);
    if (k1.isNotEmpty) _byKey[k1] = enriched;
    if (k2.isNotEmpty) _byKey[k2] = enriched;
  }

  static TreeItem? findExact(String name) => _byKey[name.toLowerCase().trim()];

  static List<TreeItem> getFeatured({int limit = 40}) {
    if (_allTrees.length <= limit) return List<TreeItem>.from(_allTrees);
    return _allTrees.sublist(0, limit);
  }

  static List<TreeItem> search(String query, {int limit = 80}) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return getFeatured(limit: limit);

    final prefixMatches = <TreeItem>[];
    final containsMatches = <TreeItem>[];

    for (final tree in _allTrees) {
      final t = tree.title.toLowerCase();
      final s = tree.scientificName.toLowerCase();
      if (t.startsWith(q) || s.startsWith(q)) {
        prefixMatches.add(tree);
      } else if (t.contains(q) ||
          s.contains(q) ||
          (tree.family?.toLowerCase().contains(q) ?? false) ||
          (tree.genus?.toLowerCase().contains(q) ?? false) ||
          (tree.region?.toLowerCase().contains(q) ?? false) ||
          tree.subtitle.toLowerCase().contains(q)) {
        containsMatches.add(tree);
      }
      if (prefixMatches.length >= limit) break;
    }

    final combined = <TreeItem>[...prefixMatches];
    final remaining = limit - combined.length;
    if (remaining > 0) {
      combined.addAll(containsMatches.take(remaining));
    }
    return combined;
  }
}

class LocalTreeStorage {
  static const String _favKey = 'saved_favorite_trees_v2';
  static const String _cachePrefix = 'tree_article_cache_v3_';

  static Future<List<TreeItem>> getFavorites() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_favKey) ?? [];
    final items = <TreeItem>[];
    for (final s in raw) {
      try {
        final decoded = json.decode(s);
        if (decoded is Map<String, dynamic>) {
          items.add(TreeItem.fromJson(decoded));
        }
      } catch (_) {}
    }
    return items;
  }

  static Future<bool> isFavorite(String cacheKey) async {
    final favs = await getFavorites();
    return favs.any((e) => e.cacheKey == cacheKey);
  }

  static Future<bool> toggleFavorite(TreeItem item) async {
    final prefs = await SharedPreferences.getInstance();
    final favs = await getFavorites();
    final exists = favs.any((e) => e.cacheKey == item.cacheKey);
    if (exists) {
      favs.removeWhere((e) => e.cacheKey == item.cacheKey);
    } else {
      favs.insert(0, item);
    }
    await prefs.setStringList(
      _favKey,
      favs.map((e) => json.encode(e.toJson())).toList(),
    );
    return !exists;
  }

  static Future<void> cacheArticle(
    String langCode,
    String cacheKey,
    Map<String, dynamic> payload,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        '$_cachePrefix${langCode}_$cacheKey',
        json.encode(payload),
      );
    } catch (_) {}
  }

  static Future<Map<String, dynamic>?> getCachedArticle(
    String langCode,
    String cacheKey,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_cachePrefix${langCode}_$cacheKey') ??
          prefs.getString('${_cachePrefix}en_$cacheKey');
      if (raw == null || raw.isEmpty) return null;
      final decoded = json.decode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }
}

const List<TreeItem> _curatedOfflineTrees = [
  TreeItem(
    title: 'Neem',
    scientificName: 'Azadirachta indica',
    subtitle: 'Medicinal evergreen tree native to the Indian subcontinent',
    region: 'India & Indian Subcontinent',
    height: '15–20 m (up to 35 m)',
    lifespan: '150–200 years',
    uses: 'Ayurvedic medicine, natural pesticide, neem oil, shade',
    offlineSummary:
        'Neem is a fast-growing drought-resistant tree in the mahogany family. Its leaves, bark, and seeds have strong antibacterial properties and are widely used in medicine and organic farming.',
    family: 'Meliaceae',
    genus: 'Azadirachta',
    order: 'Sapindales',
  ),
  TreeItem(
    title: 'Banyan',
    scientificName: 'Ficus benghalensis',
    subtitle: 'National tree of India famous for spreading aerial prop roots',
    region: 'Indian Subcontinent',
    height: '20–30 m',
    lifespan: '300–500+ years',
    uses: 'Dense shade, wildlife habitat, traditional medicine',
    offlineSummary:
        'The Banyan tree grows aerial roots from its branches that reach the soil and thicken into woody trunks, allowing a single tree to spread across acres.',
    family: 'Moraceae',
    genus: 'Ficus',
    order: 'Rosales',
  ),
  TreeItem(
    title: 'Sacred Fig (Peepal)',
    scientificName: 'Ficus religiosa',
    subtitle: 'Long-lived fig tree with heart-shaped drip-tip leaves',
    region: 'India, Nepal & Southeast Asia',
    height: '20–30 m',
    lifespan: '900–1,500+ years',
    uses: 'Air purification, bird food, shade, medicinal bark',
    offlineSummary:
        'Peepal is a large semi-evergreen tree recognized by its heart-shaped leaves with elongated tips. It provides figs year-round for birds and wildlife.',
    family: 'Moraceae',
    genus: 'Ficus',
    order: 'Rosales',
  ),
  TreeItem(
    title: 'Mango',
    scientificName: 'Mangifera indica',
    subtitle: 'Large tropical fruit tree cultivated across warm climates',
    region: 'South Asia (India & Myanmar)',
    height: '15–35 m',
    lifespan: '100–300 years',
    uses: 'Edible fruit, timber, shade, culinary leaves',
    offlineSummary:
        'Mango is one of the most cultivated tropical fruit trees in the world, with dense evergreen foliage and sweet fruits rich in vitamins A and C.',
    family: 'Anacardiaceae',
    genus: 'Mangifera',
    order: 'Sapindales',
  ),
  TreeItem(
    title: 'Teak (Sagwan)',
    scientificName: 'Tectona grandis',
    subtitle: 'Tropical hardwood prized for water-resistant golden timber',
    region: 'India, Myanmar, Thailand & Laos',
    height: '30–40 m',
    lifespan: '100–200 years',
    uses: 'Shipbuilding, luxury furniture, exterior construction',
    offlineSummary:
        'Teak is a large deciduous hardwood whose natural oils and silica make its timber naturally resistant to rot, termites, and weather.',
    family: 'Lamiaceae',
    genus: 'Tectona',
    order: 'Lamiales',
  ),
  TreeItem(
    title: 'Indian Sandalwood (Chandan)',
    scientificName: 'Santalum album',
    subtitle: 'Aromatic tree famous for fragrant heartwood oil',
    region: 'Southern India & Indonesia',
    height: '4–10 m',
    lifespan: '80–100 years',
    uses: 'Perfumery, essential oil, carving, skincare',
    offlineSummary:
        'Indian Sandalwood is a small evergreen tree that develops prized aromatic heartwood rich in santalol.',
    family: 'Santalaceae',
    genus: 'Santalum',
    order: 'Santalales',
  ),
  TreeItem(
    title: 'Jamun (Black Plum)',
    scientificName: 'Syzygium cumini',
    subtitle: 'Evergreen tropical tree bearing tangy purple-black berries',
    region: 'Indian Subcontinent & Southeast Asia',
    height: '15–30 m',
    lifespan: '100+ years',
    uses: 'Edible fruit, herbal care, durable water-resistant timber',
    offlineSummary:
        'Jamun is a fast-growing evergreen tree with glossy leaves and dark purple berries rich in antioxidants.',
    family: 'Myrtaceae',
    genus: 'Syzygium',
    order: 'Myrtales',
  ),
  TreeItem(
    title: 'Tamarind (Imli)',
    scientificName: 'Tamarindus indica',
    subtitle: 'Spreading tree producing sweet-tangy brown pods',
    region: 'Tropical Africa & India',
    height: '12–24 m',
    lifespan: '150–200 years',
    uses: 'Culinary pulp, shade avenues, hardwood timber',
    offlineSummary:
        'Tamarind is a wind-resistant tree with feathery pinnate leaves and tangy brown pods used in cuisines worldwide.',
    family: 'Fabaceae',
    genus: 'Tamarindus',
    order: 'Fabales',
  ),
  TreeItem(
    title: 'Gulmohar (Flame Tree)',
    scientificName: 'Delonix regia',
    subtitle: 'Ornamental umbrella-shaped tree with fiery scarlet flowers',
    region: 'Madagascar (widely grown in India)',
    height: '10–15 m',
    lifespan: '40–60 years',
    uses: 'Ornamental avenues, wide summer shade',
    offlineSummary:
        'Gulmohar is famous for its vibrant red-orange blossoms that burst forth in summer above fern-like foliage.',
    family: 'Fabaceae',
    genus: 'Delonix',
    order: 'Fabales',
  ),
  TreeItem(
    title: 'Moringa (Drumstick Tree)',
    scientificName: 'Moringa oleifera',
    subtitle: 'Fast-growing nutrient-rich tree with edible pods and leaves',
    region: 'Northern India (Himalayan foothills)',
    height: '8–12 m',
    lifespan: '20–40 years',
    uses: 'Nutritious vegetables, leaf powder, water-purifying seeds',
    offlineSummary:
        'Moringa thrives in warm soils and produces vitamin-dense leaves and long green drumsticks widely used in cooking.',
    family: 'Moringaceae',
    genus: 'Moringa',
    order: 'Brassicales',
  ),
  TreeItem(
    title: 'Deodar Cedar',
    scientificName: 'Cedrus deodara',
    subtitle: 'Majestic Himalayan evergreen conifer with drooping branch tips',
    region: 'Western Himalayas',
    height: '40–50 m',
    lifespan: '600–1,000 years',
    uses: 'Aromatic rot-resistant timber, essential oil',
    offlineSummary:
        'Deodar means timber of the gods in Sanskrit. Its blue-green needle clusters dominate temperate Himalayan slopes.',
    family: 'Pinaceae',
    genus: 'Cedrus',
    order: 'Pinales',
  ),
  TreeItem(
    title: 'Giant Sequoia',
    scientificName: 'Sequoiadendron giganteum',
    subtitle: 'World\'s most massive single-stem tree by volume',
    region: 'Sierra Nevada, California, USA',
    height: '50–85 m',
    lifespan: '2,000–3,200+ years',
    uses: 'Forest conservation, carbon storage',
    offlineSummary:
        'Giant Sequoias have thick fire-resistant reddish bark and cones that open after forest fires to release seeds.',
    family: 'Cupressaceae',
    genus: 'Sequoiadendron',
    order: 'Pinales',
  ),
  TreeItem(
    title: 'Coast Redwood',
    scientificName: 'Sequoia sempervirens',
    subtitle: 'Tallest living tree species on Earth, over 115 metres tall',
    region: 'Pacific Coast of North America',
    height: '80–115+ m',
    lifespan: '1,200–2,200+ years',
    uses: 'Canopy biodiversity, sustainable redwood timber',
    offlineSummary:
        'Coast Redwoods absorb coastal fog directly through their needles, growing taller than any other living tree.',
    family: 'Cupressaceae',
    genus: 'Sequoia',
    order: 'Pinales',
  ),
  TreeItem(
    title: 'African Baobab',
    scientificName: 'Adansonia digitata',
    subtitle: 'Iconic water-storing tree with a massive bottle-shaped trunk',
    region: 'Sub-Saharan Africa',
    height: '15–25 m',
    lifespan: '1,000–2,500+ years',
    uses: 'Fruit pulp, bark fibre, water storage, wildlife shelter',
    offlineSummary:
        'Known as the Tree of Life, the African Baobab stores thousands of litres of water inside its trunk to survive droughts.',
    family: 'Malvaceae',
    genus: 'Adansonia',
    order: 'Malvales',
  ),
  TreeItem(
    title: 'English Oak',
    scientificName: 'Quercus robur',
    subtitle: 'Classic deciduous hardwood supporting rich woodland biodiversity',
    region: 'Europe & Western Asia',
    height: '20–40 m',
    lifespan: '500–1,000 years',
    uses: 'Structural timber, barrels, wildlife acorns',
    offlineSummary:
        'English Oak is known for its lobed leaves and acorns; a single mature oak supports over 2,000 species.',
    family: 'Fagaceae',
    genus: 'Quercus',
    order: 'Fagales',
  ),
  TreeItem(
    title: 'Japanese Maple',
    scientificName: 'Acer palmatum',
    subtitle: 'Ornamental palmate-leaved tree famous for fiery autumn colours',
    region: 'Japan, Korea & Eastern China',
    height: '6–10 m',
    lifespan: '100+ years',
    uses: 'Landscaping, bonsai art, ornamental gardens',
    offlineSummary:
        'Japanese Maple displays star-shaped leaves that turn scarlet, crimson, and gold each autumn.',
    family: 'Sapindaceae',
    genus: 'Acer',
    order: 'Sapindales',
  ),
  TreeItem(
    title: 'Cherry Blossom (Sakura)',
    scientificName: 'Prunus serrulata',
    subtitle: 'Ornamental flowering cherry renowned for pink spring blooms',
    region: 'Japan, Korea & China',
    height: '8–12 m',
    lifespan: '30–60 years',
    uses: 'Ornamental parks, cultural festivals, pollinator nectar',
    offlineSummary:
        'Sakura trees bloom in early spring with clusters of delicate pink and white blossoms.',
    family: 'Rosaceae',
    genus: 'Prunus',
    order: 'Rosales',
  ),
  TreeItem(
    title: 'Coconut Palm',
    scientificName: 'Cocos nucifera',
    subtitle: 'Coastal tropical palm providing water, food, oil, and coir fibre',
    region: 'Tropical Coastlines Worldwide',
    height: '15–30 m',
    lifespan: '60–80 years',
    uses: 'Coconut water, copra oil, coir rope, thatching',
    offlineSummary:
        'Known as Kalpavriksha in India, every part of the Coconut Palm is useful and its buoyant nuts spread across oceans.',
    family: 'Arecaceae',
    genus: 'Cocos',
    order: 'Arecales',
  ),
];

class ScanPrediction {
  final String commonName;
  final String scientificName;
  final double confidence;
  final String source;
  final String? family;
  final String? genus;
  final String? order;
  final String? shortInfo;
  final String? assetImage;
  final String? localImagePath;

  const ScanPrediction({
    required this.commonName,
    required this.scientificName,
    required this.confidence,
    required this.source,
    this.family,
    this.genus,
    this.order,
    this.shortInfo,
    this.assetImage,
    this.localImagePath,
  });
}

class OfflinePlantClassifier {
  Interpreter? _interpreter;
  List<String> _labels = [];
  int _inputSize = 224;
  bool _isFloatInput = false;
  bool _isFloatOutput = false;
  double _outScale = 1.0 / 255.0;
  int _outZeroPoint = 0;
  int _numClasses = 0;
  bool _isReady = false;
  String? _loadError;

  final List<Map<int, double>> _recentFrames = [];

  bool get isReady => _isReady;
  String? get loadError => _loadError;
  int get labelCount => _labels.length;

  void resetSmoothing() {
    _recentFrames.clear();
  }

  Future<void> initialize() async {
    if (_isReady) return;
    try {
      final options = InterpreterOptions()..threads = 2;
      _interpreter = await Interpreter.fromAsset(
        'assets/models/plants_v1.tflite',
        options: options,
      );

      final inTensor = _interpreter!.getInputTensor(0);
      final outTensor = _interpreter!.getOutputTensor(0);
      _inputSize = inTensor.shape.length >= 3 ? inTensor.shape[1] : 224;
      _isFloatInput = inTensor.type.toString().toLowerCase().contains('float');
      _isFloatOutput = outTensor.type.toString().toLowerCase().contains('float');
      _numClasses = outTensor.shape.last;

      try {
        final qParams = outTensor.params;
        if (qParams.scale > 0) {
          _outScale = qParams.scale;
          _outZeroPoint = qParams.zeroPoint;
        }
      } catch (_) {
        _outScale = 1.0 / 255.0;
        _outZeroPoint = 0;
      }

      final labelData =
          await rootBundle.loadString('assets/models/plants_labels.txt');
      final rawLines = labelData.split(RegExp(r'\r?\n'));
      if (rawLines.isNotEmpty && rawLines.last.isEmpty) {
        rawLines.removeLast();
      }
      if (rawLines.length == _numClasses + 1 &&
          (rawLines.first.toLowerCase().contains('name') ||
              rawLines.first.toLowerCase().startsWith('id,'))) {
        rawLines.removeAt(0);
      }
      _labels = rawLines.map((line) {
        final trimmed = line.trim();
        if (trimmed.isEmpty) return '';
        final parts = trimmed.split(',');
        final clean =
            parts.length >= 2 && int.tryParse(parts.first.trim()) != null
                ? parts.sublist(1).join(',')
                : trimmed;
        return _cleanModelLabel(clean);
      }).toList();

      _isReady = true;
      _loadError = null;
    } catch (e) {
      _isReady = false;
      _loadError = 'Offline AI model error: $e';
    }
  }

  List<ScanPrediction> classifyCameraImage(
    CameraImage image,
    int sensorOrientation,
  ) {
    if (!_isReady || _interpreter == null) return [];
    final rgbBytes = _sampleCameraToRgb(image, _inputSize, sensorOrientation);
    if (rgbBytes == null) return [];
    return _runInference(rgbBytes, useSmoothing: true);
  }

  Future<List<ScanPrediction>> classifyImageFile(File file) async {
    if (!_isReady || _interpreter == null) {
      await initialize();
      if (!_isReady || _interpreter == null) return [];
    }

    final bytes = await file.readAsBytes();
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return [];
    final oriented = img.bakeOrientation(decoded);
    final resized = img.copyResizeCropSquare(
      oriented,
      size: _inputSize,
      interpolation: img.Interpolation.linear,
    );

    final rgbBytes = Uint8List(_inputSize * _inputSize * 3);
    int idx = 0;
    for (int y = 0; y < _inputSize; y++) {
      for (int x = 0; x < _inputSize; x++) {
        final p = resized.getPixel(x, y);
        rgbBytes[idx++] = p.r.toInt().clamp(0, 255);
        rgbBytes[idx++] = p.g.toInt().clamp(0, 255);
        rgbBytes[idx++] = p.b.toInt().clamp(0, 255);
      }
    }
    return _runInference(
      rgbBytes,
      useSmoothing: false,
      localImagePath: file.path,
    );
  }

  Uint8List? _sampleCameraToRgb(
    CameraImage image,
    int dstSize,
    int rotationDegrees,
  ) {
    final srcW = image.width;
    final srcH = image.height;
    if (srcW <= 0 || srcH <= 0 || image.planes.isEmpty) return null;

    final cropSize = math.min(srcW, srcH);
    final offsetX = (srcW - cropSize) ~/ 2;
    final offsetY = (srcH - cropSize) ~/ 2;
    final out = Uint8List(dstSize * dstSize * 3);

    final isYuv3 = image.planes.length >= 3;
    final isBgra = image.planes.length == 1 &&
        image.format.group == ImageFormatGroup.bgra8888;

    final yPlane = image.planes[0];
    final yBytes = yPlane.bytes;
    final yRowStride = yPlane.bytesPerRow;
    final yPixelStride = yPlane.bytesPerPixel ?? 1;

    final uPlane = isYuv3 ? image.planes[1] : null;
    final vPlane = isYuv3 ? image.planes[2] : null;
    final uBytes = uPlane?.bytes;
    final vBytes = vPlane?.bytes;
    final uRowStride = uPlane?.bytesPerRow ?? 0;
    final vRowStride = vPlane?.bytesPerRow ?? 0;
    final uPixelStride = uPlane?.bytesPerPixel ?? 1;
    final vPixelStride = vPlane?.bytesPerPixel ?? 1;

    int outIdx = 0;
    for (int dy = 0; dy < dstSize; dy++) {
      final v = (dy * cropSize) ~/ dstSize;
      for (int dx = 0; dx < dstSize; dx++) {
        final u = (dx * cropSize) ~/ dstSize;
        int sx;
        int sy;
        if (rotationDegrees == 90) {
          sx = offsetX + v;
          sy = offsetY + (cropSize - 1 - u);
        } else if (rotationDegrees == 270) {
          sx = offsetX + (cropSize - 1 - v);
          sy = offsetY + u;
        } else if (rotationDegrees == 180) {
          sx = offsetX + (cropSize - 1 - u);
          sy = offsetY + (cropSize - 1 - v);
        } else {
          sx = offsetX + u;
          sy = offsetY + v;
        }

        if (sx < 0) sx = 0;
        if (sy < 0) sy = 0;
        if (sx >= srcW) sx = srcW - 1;
        if (sy >= srcH) sy = srcH - 1;

        int r = 0;
        int g = 0;
        int b = 0;

        if (isYuv3 && uBytes != null && vBytes != null) {
          final yIdx = sy * yRowStride + sx * yPixelStride;
          final uIdx = (sy >> 1) * uRowStride + (sx >> 1) * uPixelStride;
          final vIdx = (sy >> 1) * vRowStride + (sx >> 1) * vPixelStride;
          if (yIdx < yBytes.length &&
              uIdx < uBytes.length &&
              vIdx < vBytes.length) {
            final yp = yBytes[yIdx];
            final up = uBytes[uIdx] - 128;
            final vp = vBytes[vIdx] - 128;
            r = (yp + ((1436 * vp) >> 10)).clamp(0, 255);
            g = (yp - ((352 * up + 731 * vp) >> 10)).clamp(0, 255);
            b = (yp + ((1814 * up) >> 10)).clamp(0, 255);
          }
        } else if (isBgra) {
          final pIdx = sy * yRowStride + sx * 4;
          if (pIdx + 2 < yBytes.length) {
            b = yBytes[pIdx];
            g = yBytes[pIdx + 1];
            r = yBytes[pIdx + 2];
          }
        } else {
          final yIdx = sy * srcW + sx;
          final uvStart = srcW * srcH;
          final uvIdx = uvStart + (sy >> 1) * srcW + (sx & ~1);
          if (yIdx < yBytes.length && uvIdx + 1 < yBytes.length) {
            final yp = yBytes[yIdx];
            final vp = yBytes[uvIdx] - 128;
            final up = yBytes[uvIdx + 1] - 128;
            r = (yp + ((1436 * vp) >> 10)).clamp(0, 255);
            g = (yp - ((352 * up + 731 * vp) >> 10)).clamp(0, 255);
            b = (yp + ((1814 * up) >> 10)).clamp(0, 255);
          }
        }

        out[outIdx++] = r;
        out[outIdx++] = g;
        out[outIdx++] = b;
      }
    }
    return out;
  }

  List<ScanPrediction> _runInference(
    Uint8List rgbBytes, {
    required bool useSmoothing,
    String? localImagePath,
  }) {
    final interpreter = _interpreter;
    if (interpreter == null || _numClasses <= 0) return [];

    dynamic inputObj;
    if (_isFloatInput) {
      final f = Float32List(rgbBytes.length);
      for (int i = 0; i < rgbBytes.length; i++) {
        f[i] = (rgbBytes[i] - 127.5) / 127.5;
      }
      inputObj = f.reshape([1, _inputSize, _inputSize, 3]);
    } else {
      inputObj = rgbBytes.reshape([1, _inputSize, _inputSize, 3]);
    }

    final scores = List<double>.filled(_numClasses, 0.0);
    if (_isFloatOutput) {
      final out = List.generate(1, (_) => List<double>.filled(_numClasses, 0.0));
      interpreter.run(inputObj, out);
      final row = out[0];
      for (int i = 0; i < _numClasses; i++) {
        scores[i] = row[i].clamp(0.0, 1.0);
      }
    } else {
      final out = List.generate(1, (_) => List<int>.filled(_numClasses, 0));
      interpreter.run(inputObj, out);
      final row = out[0];
      for (int i = 0; i < _numClasses; i++) {
        final dequant = (row[i] - _outZeroPoint) * _outScale;
        scores[i] = dequant.clamp(0.0, 1.0);
      }
    }

    final frameTop = <int, double>{};
    final topIndices = <int>[];
    for (int i = 0; i < _numClasses; i++) {
      final s = scores[i];
      if (s < 0.05) continue;
      if (topIndices.length < 5) {
        topIndices.add(i);
        topIndices.sort((a, b) => scores[b].compareTo(scores[a]));
      } else if (s > scores[topIndices.last]) {
        topIndices[topIndices.length - 1] = i;
        topIndices.sort((a, b) => scores[b].compareTo(scores[a]));
      }
    }
    for (final idx in topIndices) {
      frameTop[idx] = scores[idx];
    }

    Map<int, double> finalScores;
    if (useSmoothing) {
      _recentFrames.add(frameTop);
      if (_recentFrames.length > 3) {
        _recentFrames.removeAt(0);
      }
      final summed = <int, double>{};
      for (final f in _recentFrames) {
        f.forEach((k, v) {
          summed[k] = (summed[k] ?? 0.0) + v;
        });
      }
      final denom = _recentFrames.length.toDouble();
      finalScores = summed.map((k, v) => MapEntry(k, v / denom));
    } else {
      finalScores = frameTop;
    }

    final sorted = finalScores.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final results = <ScanPrediction>[];
    for (final entry in sorted) {
      if (entry.value < 0.22) continue;
      final idx = entry.key;
      if (idx >= _labels.length) continue;
      final label = _labels[idx];
      final low = label.toLowerCase();
      if (label.isEmpty ||
          low == 'background' ||
          low == 'none' ||
          low == 'id' ||
          low == 'name') {
        continue;
      }
      final offlineMatch = OfflineTreeDatabase.findExact(label);
      results.add(ScanPrediction(
        commonName: offlineMatch?.title ?? label,
        scientificName: label,
        confidence: (entry.value * 100.0).clamp(0.0, 100.0),
        source: 'Offline AI',
        family: offlineMatch?.family,
        genus: offlineMatch?.genus,
        order: offlineMatch?.order,
        shortInfo:
            offlineMatch?.subtitle ?? 'Identified on-device without internet',
        assetImage: offlineMatch?.assetImage ??
            OfflineTreeDatabase.findAssetImage(label),
        localImagePath: localImagePath,
      ));
      if (results.length >= 3) break;
    }
    return results;
  }

  void dispose() {
    _recentFrames.clear();
    _interpreter?.close();
    _interpreter = null;
    _isReady = false;
  }
}
