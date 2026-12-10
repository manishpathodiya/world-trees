import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

const Map<String, String> _wikiHeaders = {
  'User-Agent':
      'WorldTreesApp/2.1 (https://github.com/manishpathodiya/world-trees)',
  'Accept': 'application/json',
};

const String _gbifBackboneKey = 'd7dddbf4-2cf0-4f39-9b2a-bb099caae36c';
const Duration _apiTimeout = Duration(seconds: 15);
const String _scannerWorkerUrl =
    'https://world-trees-scanner.kmanish86867.workers.dev';

int _asInt(dynamic value, [int fallback = 0]) {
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
      'saved_empty': 'No saved trees yet.\nOpen any tree and tap Bookmark to save it for instant offline reading.',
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

void showLanguagePickerSheet(BuildContext context, {VoidCallback? onChanged}) {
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
                      onChanged?.call();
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
    this.family,
    this.genus,
    this.order,
  });

  String get cacheKey =>
      (scientificName.isNotEmpty ? scientificName : title).toLowerCase().trim();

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
  static bool _loaded = false;
  static Future<void>? _loadingFuture;

  static int get totalCount => _allTrees.length;
  static bool get isLoaded => _loaded;

  static Future<void> ensureLoaded() {
    if (_loaded) return Future.value();
    _loadingFuture ??= _loadInternal();
    return _loadingFuture!;
  }

  static Future<void> _loadInternal() async {
    _allTrees.clear();
    _byKey.clear();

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
    _allTrees.add(item);
    if (k1.isNotEmpty) _byKey[k1] = item;
    if (k2.isNotEmpty) _byKey[k2] = item;
  }

  static TreeItem? findExact(String name) {
    return _byKey[name.toLowerCase().trim()];
  }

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
    uses: 'Ayurvedic medicine, natural pesticide (azadirachtin), neem oil, shade',
    offlineSummary:
        'Neem is a fast-growing drought-resistant tree in the mahogany family. Its leaves, bark, and seeds have strong antibacterial and antifungal properties and are widely used in traditional medicine and organic farming.',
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
    uses: 'Dense shade, wildlife habitat, traditional medicine, cultural heritage',
    offlineSummary:
        'The Banyan tree grows aerial roots from its branches that reach the soil and thicken into woody trunks, allowing a single tree to spread across several acres and shelter entire ecosystems.',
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
    uses: 'Air purification, bird food, shade, medicinal bark and leaves',
    offlineSummary:
        'Peepal is a large semi-evergreen tree recognized by its cordate leaves with elongated tips. It plays a keystone ecological role by providing figs year-round for birds, bats, and monkeys.',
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
    uses: 'Edible fruit, timber, shade, culinary and medicinal leaves',
    offlineSummary:
        'Mango is one of the world\'s most cultivated tropical fruit trees, with dense evergreen foliage and deep taproots. Hundreds of cultivars produce sweet drupes rich in vitamins A and C.',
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
        'Teak is a large deciduous hardwood tree with broad papery leaves. Its natural silica and oleoresin content makes teak wood naturally resistant to rot, termites, and harsh weather.',
    family: 'Lamiaceae',
    genus: 'Tectona',
    order: 'Lamiales',
  ),
  TreeItem(
    title: 'Indian Sandalwood (Chandan)',
    scientificName: 'Santalum album',
    subtitle: 'Aromatic hemiparasitic tree famous for fragrant heartwood oil',
    region: 'Southern India & Indonesia',
    height: '4–10 m',
    lifespan: '80–100 years',
    uses: 'Perfumery, essential oil, carving, skincare, incense',
    offlineSummary:
        'Indian Sandalwood is a small evergreen tree that draws water and minerals from host plants via its roots. Mature trees develop prized yellow-brown aromatic heartwood rich in santalol.',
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
        'Jamun is a fast-growing evergreen tree with glossy oblong leaves and fragrant white flowers. Its dark purple berries are rich in anthocyanins and antioxidants.',
    family: 'Myrtaceae',
    genus: 'Syzygium',
    order: 'Myrtales',
  ),
  TreeItem(
    title: 'Tamarind (Imli)',
    scientificName: 'Tamarindus indica',
    subtitle: 'Spreading leguminous tree producing sweet-tangy brown pods',
    region: 'Tropical Africa & India',
    height: '12–24 m',
    lifespan: '150–200 years',
    uses: 'Culinary pulp, shade avenues, hard red timber, beverages',
    offlineSummary:
        'Tamarind is a slow-growing, wind-resistant tree with feathery pinnate leaves. Its brown pods contain tangy edible pulp used in cuisines worldwide.',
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
    uses: 'Ornamental avenue planting, wide summer shade',
    offlineSummary:
        'Gulmohar is famous for its vibrant red-orange blossoms that burst forth in late spring and summer above fern-like bipinnate foliage.',
    family: 'Fabaceae',
    genus: 'Delonix',
    order: 'Fabales',
  ),
  TreeItem(
    title: 'Ashoka Tree',
    scientificName: 'Saraca asoca',
    subtitle: 'Rainforest evergreen tree with fragrant orange-red flower clusters',
    region: 'India, Sri Lanka & Western Ghats',
    height: '7–12 m',
    lifespan: '80–100 years',
    uses: 'Ayurvedic medicine, ornamental gardens, temple groves',
    offlineSummary:
        'The true Ashoka tree is prized for its bright orange-yellow blossoms that turn crimson with age and for its dense drooping foliage.',
    family: 'Fabaceae',
    genus: 'Saraca',
    order: 'Fabales',
  ),
  TreeItem(
    title: 'Moringa (Drumstick Tree)',
    scientificName: 'Moringa oleifera',
    subtitle: 'Fast-growing nutrient-rich tree with edible pods and leaves',
    region: 'Northern India (Himalayan foothills)',
    height: '8–12 m',
    lifespan: '20–40 years',
    uses: 'Nutritious vegetables, leaf powder, water purification seeds, oil',
    offlineSummary:
        'Moringa thrives in arid and semi-arid soils and produces vitamin-dense leaves and long green drumsticks used widely in South Asian cooking and nutrition programs.',
    family: 'Moringaceae',
    genus: 'Moringa',
    order: 'Brassicales',
  ),
  TreeItem(
    title: 'Giant Sequoia',
    scientificName: 'Sequoiadendron giganteum',
    subtitle: 'World\'s most massive single-stem tree by volume',
    region: 'Sierra Nevada, California, USA',
    height: '50–85 m',
    lifespan: '2,000–3,200+ years',
    uses: 'Forest conservation, carbon storage, ecological heritage',
    offlineSummary:
        'Giant Sequoias have thick, spongy, fire-resistant reddish bark up to 90 cm deep. Forest fires actually help open their cones so seeds can germinate on mineral-rich ash.',
    family: 'Cupressaceae',
    genus: 'Sequoiadendron',
    order: 'Pinales',
  ),
  TreeItem(
    title: 'Coast Redwood',
    scientificName: 'Sequoia sempervirens',
    subtitle: 'Tallest living tree species on Earth, reaching over 115 metres',
    region: 'Pacific Coast of North America',
    height: '80–115+ m',
    lifespan: '1,200–2,200+ years',
    uses: 'Biodiversity canopy habitat, sustainable redwood timber',
    offlineSummary:
        'Coast Redwoods thrive in coastal fog belts where they absorb up to 40% of their moisture directly through their needles, towering above all other trees on Earth.',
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
    uses: 'Nutrient-rich fruit pulp, bark fibre, water storage, wildlife shelter',
    offlineSummary:
        'Called the Tree of Life, the African Baobab can store over 100,000 litres of water inside its swollen fibrous trunk to survive prolonged savanna droughts.',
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
    uses: 'Structural timber, barrels, wildlife acorns, parkland shade',
    offlineSummary:
        'English Oak is recognizable by its lobed leaves and stalked acorns. A single mature oak supports over 2,000 species of birds, insects, fungi, and lichens.',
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
        'Japanese Maple displays delicate five-to-nine-lobed star-shaped leaves that transform into brilliant shades of scarlet, crimson, and gold each autumn.',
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
        'Sakura trees bloom spectacularly in early spring with clusters of delicate pink and white blossoms before their serrated green leaves fully emerge.',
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
    uses: 'Coconut water, copra oil, coir rope, thatching, wood',
    offlineSummary:
        'Known as Kalpavriksha in India, every part of the Coconut Palm is useful. Its buoyant fibrous nuts float across oceans to colonize distant tropical shores.',
    family: 'Arecaceae',
    genus: 'Cocos',
    order: 'Arecales',
  ),
  TreeItem(
    title: 'Deodar Cedar',
    scientificName: 'Cedrus deodara',
    subtitle: 'Majestic Himalayan evergreen conifer with graceful drooping tips',
    region: 'Western Himalayas (India, Nepal, Pakistan)',
    height: '40–50 m',
    lifespan: '600–1,000 years',
    uses: 'Aromatic rot-resistant timber, essential oil, mountain forestry',
    offlineSummary:
        'Deodar means timber of the gods in Sanskrit. Its blue-green needle clusters and conical crown dominate temperate Himalayan mountain slopes.',
    family: 'Pinaceae',
    genus: 'Cedrus',
    order: 'Pinales',
  ),
  TreeItem(
    title: 'Weeping Willow',
    scientificName: 'Salix babylonica',
    subtitle: 'Waterside deciduous tree with cascading curtain-like branches',
    region: 'Northern China (widely planted globally)',
    height: '12–20 m',
    lifespan: '40–75 years',
    uses: 'Streambank erosion control, ornamental lakesides, basketry',
    offlineSummary:
        'Weeping Willow thrives beside rivers and lakes with narrow lance-shaped leaves hanging on long golden-green shoots. Willow bark naturally contains salicin.',
    family: 'Salicaceae',
    genus: 'Salix',
    order: 'Malpighiales',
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

  const ScanPrediction({
    required this.commonName,
    required this.scientificName,
    required this.confidence,
    required this.source,
    this.family,
    this.genus,
    this.order,
    this.shortInfo,
  });
}

class OfflinePlantClassifier {
  Interpreter? _interpreter;
  List<String> _labels = [];
  int _inputSize = 224;
  bool _isFloatInput = false;
  bool _isFloatOutput = false;
  int _numClasses = 0;
  bool _isReady = false;
  String? _loadError;

  bool get isReady => _isReady;
  String? get loadError => _loadError;
  int get labelCount => _labels.length;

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

      final labelData =
          await rootBundle.loadString('assets/models/plants_labels.txt');
      _labels = labelData.split('\n').map(_cleanModelLabel).toList();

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
    return _runInference(rgbBytes);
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
    final resized = img.copyResizeCropSquare(oriented, size: _inputSize);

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
    return _runInference(rgbBytes);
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

    final uBytes = isYuv3 ? image.planes[1].bytes : null;
    final vBytes = isYuv3 ? image.planes[2].bytes : null;
    final uvRowStride = isYuv3 ? image.planes[1].bytesPerRow : 0;
    final uvPixelStride = isYuv3 ? (image.planes[1].bytesPerPixel ?? 1) : 1;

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
          final yIdx = sy * yRowStride + sx;
          final uvIdx = (sy >> 1) * uvRowStride + (sx >> 1) * uvPixelStride;
          if (yIdx < yBytes.length &&
              uvIdx < uBytes.length &&
              uvIdx < vBytes.length) {
            final yp = yBytes[yIdx];
            final up = uBytes[uvIdx] - 128;
            final vp = vBytes[uvIdx] - 128;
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

  List<ScanPrediction> _runInference(Uint8List rgbBytes) {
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
        scores[i] = row[i];
      }
    } else {
      final out = List.generate(1, (_) => List<int>.filled(_numClasses, 0));
      interpreter.run(inputObj, out);
      final row = out[0];
      for (int i = 0; i < _numClasses; i++) {
        scores[i] = row[i] / 255.0;
      }
    }

    final topIndices = <int>[];
    for (int i = 0; i < _numClasses; i++) {
      final s = scores[i];
      if (s < 0.06) continue;
      if (topIndices.length < 5) {
        topIndices.add(i);
        topIndices.sort((a, b) => scores[b].compareTo(scores[a]));
      } else if (s > scores[topIndices.last]) {
        topIndices[topIndices.length - 1] = i;
        topIndices.sort((a, b) => scores[b].compareTo(scores[a]));
      }
    }

    final results = <ScanPrediction>[];
    for (final idx in topIndices) {
      if (idx >= _labels.length) continue;
      final label = _labels[idx];
      if (label.isEmpty ||
          label.toLowerCase() == 'background' ||
          label.toLowerCase() == 'none') {
        continue;
      }
      final offlineMatch = OfflineTreeDatabase.findExact(label);
      results.add(ScanPrediction(
        commonName: offlineMatch?.title ?? label,
        scientificName: label,
        confidence: (scores[idx] * 100.0).clamp(0.0, 100.0),
        source: 'Offline AI',
        family: offlineMatch?.family,
        genus: offlineMatch?.genus,
        order: offlineMatch?.order,
        shortInfo: offlineMatch?.subtitle ??
            'Identified on-device without internet',
      ));
      if (results.length >= 3) break;
    }
    return results;
  }

  void dispose() {
    _interpreter?.close();
    _interpreter = null;
    _isReady = false;
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppStrings.loadSavedLanguage();
  runApp(const WorldTreesApp());
}

class WorldTreesApp extends StatelessWidget {
  const WorldTreesApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppStrings.langNotifier,
      builder: (context, langCode, _) {
        final lang = AppStrings.current;
        return MaterialApp(
          title: AppStrings.t('app_title'),
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF1B5E20),
              brightness: Brightness.light,
            ),
            useMaterial3: true,
            scaffoldBackgroundColor: const Color(0xFFF4F7F3),
          ),
          builder: (context, child) {
            return Directionality(
              textDirection:
                  lang.isRtl ? TextDirection.rtl : TextDirection.ltr,
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: const MainShell(),
        );
      },
    );
  }
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _tabIndex = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tabIndex,
        children: const [
          TreeHomeScreen(),
          SavedTreesScreen(),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const LiveScannerScreen()),
          );
        },
        backgroundColor: const Color(0xFF1B5E20),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.center_focus_strong),
        label: Text(AppStrings.t('live_scan')),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.park_outlined),
            selectedIcon: const Icon(Icons.park),
            label: AppStrings.t('explore'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.bookmark_border),
            selectedIcon: const Icon(Icons.bookmark),
            label: AppStrings.t('saved'),
          ),
        ],
      ),
    );
  }
}

class TreeHomeScreen extends StatefulWidget {
  const TreeHomeScreen({super.key});

  @override
  State<TreeHomeScreen> createState() => _TreeHomeScreenState();
}

class _TreeHomeScreenState extends State<TreeHomeScreen> {
  final TextEditingController _searchController = TextEditingController();
  List<TreeItem> _trees = [];
  bool _isLoading = true;
  int _searchMode = 0;
  bool _showingFeatured = true;
  bool _isOfflineBanner = false;

  @override
  void initState() {
    super.initState();
    _initDatabase();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _initDatabase() async {
    await OfflineTreeDatabase.ensureLoaded();
    if (!mounted) return;
    _loadFeaturedWithImages();
  }

  Future<void> _loadFeaturedWithImages() async {
    final featured = OfflineTreeDatabase.getFeatured(limit: 40);
    setState(() {
      _showingFeatured = true;
      _trees = featured;
      _isLoading = false;
      _isOfflineBanner = false;
    });

    try {
      final top = featured.take(20).toList();
      final titles = top.map((t) => t.scientificName).join('|');
      final url = Uri.parse(
        'https://en.wikipedia.org/w/api.php'
        '?action=query&format=json&redirects=1'
        '&prop=pageimages&piprop=thumbnail&pithumbsize=320'
        '&titles=${Uri.encodeComponent(titles)}',
      );
      final response =
          await http.get(url, headers: _wikiHeaders).timeout(_apiTimeout);
      if (response.statusCode != 200 || !mounted) return;

      final data = json.decode(response.body);
      final query = data['query'];
      if (query is! Map) return;

      final Map<String, String> redirectMap = {};
      if (query['redirects'] is List) {
        for (final r in query['redirects']) {
          if (r is Map && r['from'] != null && r['to'] != null) {
            redirectMap[r['from'].toString().toLowerCase()] =
                r['to'].toString().toLowerCase();
          }
        }
      }

      final Map<String, String> titleToThumb = {};
      if (query['pages'] is Map) {
        for (final page in (query['pages'] as Map).values) {
          if (page is Map) {
            final t = page['title']?.toString().toLowerCase();
            final src = page['thumbnail']?['source']?.toString();
            if (t != null && src != null && src.isNotEmpty) {
              titleToThumb[t] = src;
            }
          }
        }
      }

      if (!mounted || !_showingFeatured) return;
      setState(() {
        _trees = featured.map((item) {
          final key = item.scientificName.toLowerCase();
          final target = redirectMap[key] ?? key;
          final thumb = titleToThumb[target] ?? titleToThumb[key];
          if (thumb == null) return item;
          return TreeItem(
            title: item.title,
            scientificName: item.scientificName,
            subtitle: item.subtitle,
            region: item.region,
            height: item.height,
            lifespan: item.lifespan,
            uses: item.uses,
            offlineSummary: item.offlineSummary,
            imageUrl: thumb,
            family: item.family,
            genus: item.genus,
            order: item.order,
          );
        }).toList();
      });
    } catch (_) {}
  }

  Future<void> _searchTrees(String rawQuery) async {
    final query = rawQuery.trim();
    if (query.isEmpty) {
      _loadFeaturedWithImages();
      return;
    }

    setState(() {
      _showingFeatured = false;
      _isLoading = true;
      _isOfflineBanner = false;
    });

    if (_searchMode == 0) {
      await _searchOfflineDatabase(query);
    } else if (_searchMode == 1) {
      await _searchWikipediaTrees(query);
    } else {
      await _searchGbifPlants(query);
    }
  }

  Future<void> _searchOfflineDatabase(String query) async {
    await OfflineTreeDatabase.ensureLoaded();
    final matches = OfflineTreeDatabase.search(query, limit: 80);
    if (!mounted) return;
    setState(() {
      _trees = matches;
      _isLoading = false;
    });
  }

  Future<void> _searchWikipediaTrees(String query) async {
    final langCode = AppStrings.code;
    try {
      final results = await _queryWikiSearch(langCode, query);
      if (results.isNotEmpty) {
        if (!mounted) return;
        setState(() {
          _trees = results;
          _isLoading = false;
        });
        return;
      }
      if (langCode != 'en') {
        final enResults = await _queryWikiSearch('en', query);
        if (enResults.isNotEmpty && mounted) {
          setState(() {
            _trees = enResults;
            _isLoading = false;
          });
          return;
        }
      }
      await _fallbackOfflineSearch(query);
    } catch (_) {
      await _fallbackOfflineSearch(query);
    }
  }

  Future<List<TreeItem>> _queryWikiSearch(String langCode, String query) async {
    final searchTerm =
        (langCode == 'en' && !query.contains(' ')) ? '$query tree' : query;
    final url = Uri.parse(
      'https://$langCode.wikipedia.org/w/api.php'
      '?action=query&format=json&generator=search'
      '&gsrsearch=${Uri.encodeComponent(searchTerm)}'
      '&gsrnamespace=0&gsrlimit=20'
      '&prop=pageimages|extracts|description|pageprops'
      '&piprop=thumbnail&pithumbsize=320'
      '&exintro=1&explaintext=1&exchars=200&exlimit=20',
    );
    final response =
        await http.get(url, headers: _wikiHeaders).timeout(_apiTimeout);
    if (response.statusCode != 200) return [];

    final data = json.decode(response.body);
    final pagesMap = data['query']?['pages'];
    if (pagesMap is! Map || pagesMap.isEmpty) return [];

    final pagesList = pagesMap.values.whereType<Map>().toList()
      ..sort((a, b) =>
          _asInt(a['index'], 9999).compareTo(_asInt(b['index'], 9999)));

    final results = <TreeItem>[];
    for (final p in pagesList) {
      final pageProps = p['pageprops'];
      if (pageProps is Map && pageProps.containsKey('disambiguation')) {
        continue;
      }
      final title = p['title']?.toString().trim() ?? '';
      if (title.isEmpty) continue;
      final desc = p['description']?.toString().trim();
      final extract = p['extract']?.toString().trim();
      final subtitle = (desc != null && desc.isNotEmpty)
          ? desc
          : (extract != null && extract.isNotEmpty)
              ? extract
              : 'World tree encyclopedia entry';
      final thumb = p['thumbnail']?['source']?.toString();

      results.add(TreeItem(
        title: title,
        scientificName: title,
        subtitle: subtitle,
        imageUrl: thumb,
      ));
    }
    return results;
  }

  Future<void> _fallbackOfflineSearch(String query) async {
    await _searchOfflineDatabase(query);
    if (mounted) {
      setState(() => _isOfflineBanner = true);
    }
  }

  Future<void> _searchGbifPlants(String query) async {
    try {
      final url = Uri.parse(
        'https://api.gbif.org/v1/species/search'
        '?q=${Uri.encodeComponent(query)}'
        '&higherTaxonKey=6'
        '&datasetKey=$_gbifBackboneKey'
        '&rank=SPECIES'
        '&status=ACCEPTED'
        '&limit=30',
      );
      final response = await http.get(url).timeout(_apiTimeout);
      if (!mounted) return;

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final rawList = (data['results'] as List?) ?? [];
        final seen = <String>{};
        final results = <TreeItem>[];

        for (final item in rawList) {
          if (item is! Map) continue;
          if (item['kingdom']?.toString() != 'Plantae') continue;
          final canonical = item['canonicalName']?.toString().trim() ?? '';
          if (canonical.isEmpty || seen.contains(canonical)) continue;
          seen.add(canonical);

          String commonName = '';
          final vernaculars = item['vernacularNames'];
          if (vernaculars is List) {
            for (final v in vernaculars) {
              if (v is Map &&
                  (v['language'] == 'eng' || v['language'] == 'en') &&
                  v['vernacularName'] != null) {
                final candidate = v['vernacularName'].toString().trim();
                if (candidate.isNotEmpty) {
                  commonName = candidate;
                  break;
                }
              }
            }
          }

          final family = item['family']?.toString();
          final order = item['order']?.toString();
          final genus = item['genus']?.toString();
          final offlineRec = OfflineTreeDatabase.findExact(canonical);

          results.add(TreeItem(
            title: commonName.isNotEmpty
                ? commonName
                : (offlineRec?.title ?? canonical),
            scientificName: canonical,
            subtitle: offlineRec?.subtitle ??
                'Family: ${family ?? 'Plantae'}${order != null ? ' • Order: $order' : ''}',
            offlineSummary: offlineRec?.offlineSummary,
            family: family ?? offlineRec?.family,
            genus: genus ?? offlineRec?.genus,
            order: order ?? offlineRec?.order,
          ));
        }

        setState(() {
          _trees = results;
          _isLoading = false;
        });
      } else {
        await _fallbackOfflineSearch(query);
      }
    } catch (_) {
      await _fallbackOfflineSearch(query);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hint = _searchMode == 0
        ? AppStrings.t('search_offline_hint')
        : _searchMode == 1
            ? AppStrings.t('search_wiki_hint')
            : AppStrings.t('search_gbif_hint');

    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.t('app_title')),
        backgroundColor: const Color(0xFF1B5E20),
        foregroundColor: Colors.white,
        actions: [
          TextButton.icon(
            onPressed: () => showLanguagePickerSheet(context),
            icon: const Icon(Icons.language, color: Colors.white, size: 20),
            label: Text(
              AppStrings.code.toUpperCase(),
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.center_focus_strong),
            tooltip: AppStrings.t('live_scan'),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const LiveScannerScreen()),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                filled: true,
                fillColor: Colors.white,
                hintText: hint,
                prefixIcon: const Icon(Icons.search),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_searchController.text.isNotEmpty)
                      IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          _loadFeaturedWithImages();
                        },
                      ),
                    IconButton(
                      icon: const Icon(Icons.arrow_forward),
                      onPressed: () => _searchTrees(_searchController.text),
                    ),
                  ],
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onChanged: (val) {
                setState(() {});
                if (_searchMode == 0 && OfflineTreeDatabase.isLoaded) {
                  if (val.trim().isEmpty) {
                    _loadFeaturedWithImages();
                  } else {
                    setState(() {
                      _showingFeatured = false;
                      _trees = OfflineTreeDatabase.search(val, limit: 80);
                    });
                  }
                }
              },
              onSubmitted: _searchTrees,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    label: Text(
                      '${AppStrings.t('mode_offline')} (${OfflineTreeDatabase.totalCount})',
                    ),
                    selected: _searchMode == 0,
                    onSelected: (s) {
                      if (s && _searchMode != 0) {
                        setState(() => _searchMode = 0);
                        if (_searchController.text.trim().isNotEmpty) {
                          _searchTrees(_searchController.text);
                        } else {
                          _loadFeaturedWithImages();
                        }
                      }
                    },
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text(AppStrings.t('mode_wiki')),
                    selected: _searchMode == 1,
                    onSelected: (s) {
                      if (s && _searchMode != 1) {
                        setState(() => _searchMode = 1);
                        if (_searchController.text.trim().isNotEmpty) {
                          _searchTrees(_searchController.text);
                        }
                      }
                    },
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text(AppStrings.t('mode_gbif')),
                    selected: _searchMode == 2,
                    onSelected: (s) {
                      if (s && _searchMode != 2) {
                        setState(() => _searchMode = 2);
                        if (_searchController.text.trim().isNotEmpty) {
                          _searchTrees(_searchController.text);
                        }
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
          if (_isOfflineBanner)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.amber.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.amber.shade200),
              ),
              child: Text(
                AppStrings.t('offline_notice'),
                style: const TextStyle(fontSize: 12),
              ),
            ),
          const SizedBox(height: 6),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: const [
                'Neem',
                'Banyan',
                'Peepal',
                'Mango',
                'Teak',
                'Oak',
                'Pine',
                'Baobab',
                'Maple',
                'Eucalyptus',
                'Acacia',
                'Ficus',
                'Palm',
              ]
                  .map((name) => Padding(
                        padding: const EdgeInsets.only(right: 8.0),
                        child: ActionChip(
                          label: Text(name),
                          onPressed: () {
                            _searchController.text = name;
                            _searchTrees(name);
                          },
                        ),
                      ))
                  .toList(),
            ),
          ),
          if (_showingFeatured && OfflineTreeDatabase.isLoaded)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  '${AppStrings.t('offline_ready_prefix')}: ${OfflineTreeDatabase.totalCount}',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.green.shade900,
                  ),
                ),
              ),
            ),
          Expanded(
            child: _isLoading
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(),
                        const SizedBox(height: 12),
                        Text(AppStrings.t('loading_offline_db')),
                      ],
                    ),
                  )
                : _trees.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Text(
                            AppStrings.t('no_results'),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 84, top: 4),
                        itemCount: _trees.length,
                        itemBuilder: (context, index) =>
                            _TreeCard(tree: _trees[index]),
                      ),
          ),
        ],
      ),
    );
  }
}

class SavedTreesScreen extends StatefulWidget {
  const SavedTreesScreen({super.key});

  @override
  State<SavedTreesScreen> createState() => _SavedTreesScreenState();
}

class _SavedTreesScreenState extends State<SavedTreesScreen> {
  List<TreeItem> _saved = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await LocalTreeStorage.getFavorites();
    if (mounted) setState(() => _saved = list);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.t('saved')),
        backgroundColor: const Color(0xFF1B5E20),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.language),
            onPressed: () => showLanguagePickerSheet(context),
          ),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _saved.isEmpty
            ? ListView(
                children: [
                  const SizedBox(height: 120),
                  const Icon(Icons.bookmark_border,
                      size: 64, color: Colors.grey),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Text(
                      AppStrings.t('saved_empty'),
                      textAlign: TextAlign.center,
                      style:
                          const TextStyle(fontSize: 15, color: Colors.black54),
                    ),
                  ),
                ],
              )
            : ListView.builder(
                padding: const EdgeInsets.only(bottom: 84, top: 8),
                itemCount: _saved.length,
                itemBuilder: (context, index) => _TreeCard(
                  tree: _saved[index],
                  onReturn: _load,
                ),
              ),
      ),
    );
  }
}

class _TreeCard extends StatelessWidget {
  final TreeItem tree;
  final VoidCallback? onReturn;
  const _TreeCard({required this.tree, this.onReturn});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 1,
      color: Colors.white,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ListTile(
        contentPadding: const EdgeInsets.all(10),
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: tree.imageUrl != null
              ? Image.network(
                  tree.imageUrl!,
                  headers: _wikiHeaders,
                  width: 60,
                  height: 60,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => _placeholder(),
                )
              : _placeholder(),
        ),
        title: Text(
          tree.title,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (tree.scientificName.isNotEmpty &&
                tree.scientificName != tree.title)
              Text(
                tree.scientificName,
                style: TextStyle(
                  fontStyle: FontStyle.italic,
                  fontSize: 12,
                  color: Colors.green.shade800,
                ),
              ),
            if (tree.region != null)
              Text(
                '${AppStrings.t('native_prefix')}: ${tree.region}',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
              ),
            const SizedBox(height: 2),
            Text(
              tree.subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13),
            ),
          ],
        ),
        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => TreeDetailScreen(tree: tree)),
          );
          onReturn?.call();
        },
      ),
    );
  }

  Widget _placeholder() {
    return Container(
      width: 60,
      height: 60,
      color: Colors.green.shade50,
      child: const Icon(Icons.park, color: Color(0xFF1B5E20), size: 30),
    );
  }
}

class _ArticleSection {
  final String? heading;
  final String body;
  const _ArticleSection({this.heading, required this.body});
}

class TreeDetailScreen extends StatefulWidget {
  final TreeItem tree;
  const TreeDetailScreen({super.key, required this.tree});

  @override
  State<TreeDetailScreen> createState() => _TreeDetailScreenState();
}

class _TreeDetailScreenState extends State<TreeDetailScreen> {
  List<_ArticleSection> _sections = [];
  String? _imageUrl;
  String _displayTitle = '';
  String _scientificName = '';
  String _family = 'N/A';
  String _genus = 'N/A';
  String _order = 'N/A';
  bool _isLoading = true;
  bool _isSaved = false;

  @override
  void initState() {
    super.initState();
    final localMatch =
        OfflineTreeDatabase.findExact(widget.tree.scientificName) ??
            OfflineTreeDatabase.findExact(widget.tree.title);

    _displayTitle = widget.tree.title;
    _scientificName = widget.tree.scientificName.isNotEmpty
        ? widget.tree.scientificName
        : (localMatch?.scientificName ?? widget.tree.title);
    _imageUrl = widget.tree.imageUrl;
    _family = widget.tree.family ?? localMatch?.family ?? 'N/A';
    _genus = widget.tree.genus ?? localMatch?.genus ?? 'N/A';
    _order = widget.tree.order ?? localMatch?.order ?? 'N/A';

    final offlineText =
        widget.tree.offlineSummary ?? localMatch?.offlineSummary;
    if (offlineText != null && offlineText.isNotEmpty) {
      _sections = [_ArticleSection(body: offlineText)];
    }

    _initDetails();
  }

  Future<void> _initDetails() async {
    final langCode = AppStrings.code;
    final saved = await LocalTreeStorage.isFavorite(widget.tree.cacheKey);
    final cached =
        await LocalTreeStorage.getCachedArticle(langCode, widget.tree.cacheKey);

    if (mounted) {
      setState(() {
        _isSaved = saved;
        if (cached != null) {
          _family = cached['family']?.toString() ?? _family;
          _genus = cached['genus']?.toString() ?? _genus;
          _order = cached['order']?.toString() ?? _order;
          _imageUrl = cached['imageUrl']?.toString() ?? _imageUrl;
          final cachedSections = cached['sections'];
          if (cachedSections is List && cachedSections.isNotEmpty) {
            _sections = cachedSections
                .whereType<Map>()
                .map((m) => _ArticleSection(
                      heading: m['heading']?.toString(),
                      body: m['body']?.toString() ?? '',
                    ))
                .where((s) => s.body.isNotEmpty)
                .toList();
          }
        }
      });
    }

    await Future.wait([
      _fetchWikiDetails(langCode),
      _fetchGbifTaxonomy(),
    ]);

    if (mounted) {
      setState(() => _isLoading = false);
      if (_sections.isNotEmpty) {
        await LocalTreeStorage.cacheArticle(langCode, widget.tree.cacheKey, {
          'family': _family,
          'genus': _genus,
          'order': _order,
          'imageUrl': _imageUrl,
          'sections': _sections
              .map((s) => {'heading': s.heading, 'body': s.body})
              .toList(),
        });
      }
    }
  }

  Future<void> _toggleSave() async {
    final itemToSave = TreeItem(
      title: _displayTitle,
      scientificName: _scientificName,
      subtitle: widget.tree.subtitle.isNotEmpty
          ? widget.tree.subtitle
          : (_sections.isNotEmpty ? _sections.first.body : 'Saved tree'),
      region: widget.tree.region,
      height: widget.tree.height,
      lifespan: widget.tree.lifespan,
      uses: widget.tree.uses,
      offlineSummary: widget.tree.offlineSummary ??
          (_sections.isNotEmpty ? _sections.first.body : null),
      imageUrl: _imageUrl,
      family: _family,
      genus: _genus,
      order: _order,
    );
    final nowSaved = await LocalTreeStorage.toggleFavorite(itemToSave);
    if (!mounted) return;
    setState(() => _isSaved = nowSaved);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          nowSaved
              ? AppStrings.t('saved_toast')
              : AppStrings.t('removed_toast'),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  List<_ArticleSection> _parseWikiArticle(String rawText) {
    const skipHeadings = {
      'see also',
      'references',
      'external links',
      'further reading',
      'notes',
      'bibliography',
      'gallery',
      'citations',
      'sources',
    };

    final lines = rawText.split('\n');
    final sections = <_ArticleSection>[];
    String? currentHeading;
    final buffer = StringBuffer();
    bool skipping = false;

    void flush() {
      final text = buffer.toString().trim();
      if (text.isNotEmpty) {
        sections.add(_ArticleSection(heading: currentHeading, body: text));
      }
      buffer.clear();
    }

    for (final line in lines) {
      final trimmed = line.trim();
      final headingMatch = RegExp(r'^={2,}\s*(.+?)\s*={2,}$').firstMatch(trimmed);
      if (headingMatch != null) {
        flush();
        final heading = headingMatch.group(1)!.trim();
        if (skipHeadings.contains(heading.toLowerCase())) {
          skipping = true;
          currentHeading = null;
        } else {
          skipping = false;
          currentHeading = heading;
        }
        continue;
      }

      if (skipping) continue;
      if (trimmed.isEmpty) {
        if (buffer.isNotEmpty) buffer.writeln();
      } else {
        buffer.writeln(trimmed);
      }
    }
    flush();

    if (sections.length > 6) {
      return sections.sublist(0, 6);
    }
    return sections;
  }

  Future<void> _fetchWikiDetails(String langCode) async {
    final primaryQuery =
        _scientificName.isNotEmpty ? _scientificName : _displayTitle;

    if (await _fetchWikiPageByTitle(langCode, primaryQuery)) return;
    if (langCode != 'en') {
      final localFound = await _findClosestWikiTitle(langCode, primaryQuery);
      if (localFound != null &&
          await _fetchWikiPageByTitle(langCode, localFound)) {
        return;
      }
    }

    if (langCode != 'en') {
      if (await _fetchWikiPageByTitle('en', primaryQuery)) return;
    }
    final enFound = await _findClosestWikiTitle('en', primaryQuery);
    if (enFound != null && await _fetchWikiPageByTitle('en', enFound)) return;

    final genusName = _genus != 'N/A'
        ? _genus
        : (primaryQuery.contains(' ') ? primaryQuery.split(' ').first : '');
    if (genusName.isNotEmpty &&
        genusName.toLowerCase() != primaryQuery.toLowerCase()) {
      if (await _fetchWikiPageByTitle(langCode, genusName)) return;
      if (langCode != 'en' && await _fetchWikiPageByTitle('en', genusName)) {
        return;
      }
    }

    if (mounted && _sections.isEmpty) {
      setState(() {
        _sections = [
          _ArticleSection(
            body: widget.tree.subtitle.isNotEmpty
                ? widget.tree.subtitle
                : 'Botanical entry for "$primaryQuery" (Family: $_family, Genus: $_genus, Order: $_order).',
          ),
        ];
      });
    }
  }

  Future<String?> _findClosestWikiTitle(String langCode, String query) async {
    try {
      final searchUrl = Uri.parse(
        'https://$langCode.wikipedia.org/w/api.php'
        '?action=query&format=json&list=search'
        '&srsearch=${Uri.encodeComponent(query)}'
        '&srnamespace=0&srlimit=1',
      );
      final resp =
          await http.get(searchUrl, headers: _wikiHeaders).timeout(_apiTimeout);
      if (resp.statusCode == 200) {
        final data = json.decode(resp.body);
        final list = data['query']?['search'];
        if (list is List && list.isNotEmpty) {
          return list[0]['title']?.toString();
        }
      }
    } catch (_) {}
    return null;
  }

  Future<bool> _fetchWikiPageByTitle(String langCode, String title) async {
    try {
      final url = Uri.parse(
        'https://$langCode.wikipedia.org/w/api.php'
        '?action=query&format=json&redirects=1'
        '&prop=extracts|pageimages&explaintext=1&exsectionformat=wiki'
        '&piprop=thumbnail&pithumbsize=1000'
        '&titles=${Uri.encodeComponent(title)}',
      );
      final response =
          await http.get(url, headers: _wikiHeaders).timeout(_apiTimeout);
      if (response.statusCode != 200) return false;

      final data = json.decode(response.body);
      final pages = data['query']?['pages'];
      if (pages is! Map || pages.isEmpty) return false;

      final page = pages.values.first;
      if (page is! Map || page.containsKey('missing')) return false;

      final extract = page['extract']?.toString().trim() ?? '';
      if (extract.isEmpty) return false;

      final parsed = _parseWikiArticle(extract);
      if (parsed.isEmpty) return false;

      final thumb = page['thumbnail']?['source']?.toString();
      if (mounted) {
        setState(() {
          _sections = parsed;
          if (thumb != null && thumb.isNotEmpty) {
            _imageUrl = thumb;
          }
        });
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _fetchGbifTaxonomy() async {
    if (_family != 'N/A' && _genus != 'N/A' && _order != 'N/A') return;
    try {
      final queryName =
          _scientificName.isNotEmpty ? _scientificName : _displayTitle;
      final url = Uri.parse(
        'https://api.gbif.org/v1/species/match'
        '?name=${Uri.encodeComponent(queryName)}&kingdom=Plantae',
      );
      final response = await http.get(url).timeout(_apiTimeout);
      if (response.statusCode == 200 && mounted) {
        final data = json.decode(response.body);
        if (data['matchType'] != 'NONE' && data['kingdom'] == 'Plantae') {
          setState(() {
            _scientificName =
                data['canonicalName']?.toString() ?? _scientificName;
            _family = data['family']?.toString() ?? _family;
            _genus = data['genus']?.toString() ?? _genus;
            _order = data['order']?.toString() ?? _order;
          });
        }
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_displayTitle),
        backgroundColor: const Color(0xFF1B5E20),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.language),
            onPressed: () => showLanguagePickerSheet(
              context,
              onChanged: () {
                setState(() => _isLoading = true);
                _initDetails();
              },
            ),
          ),
          IconButton(
            icon: Icon(_isSaved ? Icons.bookmark : Icons.bookmark_border),
            onPressed: _toggleSave,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: _imageUrl != null
                  ? Image.network(
                      _imageUrl!,
                      headers: _wikiHeaders,
                      height: 240,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => _heroPlaceholder(),
                    )
                  : _heroPlaceholder(),
            ),
            const SizedBox(height: 16),
            Text(
              _displayTitle,
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            if (_scientificName.isNotEmpty && _scientificName != _displayTitle)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  _scientificName,
                  style: TextStyle(
                    fontSize: 16,
                    fontStyle: FontStyle.italic,
                    color: Colors.green.shade800,
                  ),
                ),
              ),
            const SizedBox(height: 14),
            if (widget.tree.region != null ||
                widget.tree.height != null ||
                widget.tree.lifespan != null ||
                widget.tree.uses != null)
              Card(
                elevation: 0,
                color: Colors.green.shade50,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppStrings.t('quick_facts'),
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      if (widget.tree.region != null)
                        _infoRow(AppStrings.t('region'), widget.tree.region!),
                      if (widget.tree.height != null)
                        _infoRow(AppStrings.t('height'), widget.tree.height!),
                      if (widget.tree.lifespan != null)
                        _infoRow(
                            AppStrings.t('lifespan'), widget.tree.lifespan!),
                      if (widget.tree.uses != null)
                        _infoRow(AppStrings.t('uses'), widget.tree.uses!),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Card(
              elevation: 0,
              color: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: Colors.green.shade100),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppStrings.t('taxonomy'),
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    _infoRow(AppStrings.t('kingdom'), 'Plantae'),
                    _infoRow(AppStrings.t('order'), _order),
                    _infoRow(AppStrings.t('family'), _family),
                    _infoRow(AppStrings.t('genus'), _genus),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              AppStrings.t('about_tree'),
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            if (_isLoading && _sections.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              )
            else
              ..._sections.map((section) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (section.heading != null) ...[
                        Text(
                          section.heading!,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.green.shade900,
                          ),
                        ),
                        const SizedBox(height: 6),
                      ],
                      Text(
                        section.body,
                        style: const TextStyle(fontSize: 15, height: 1.6),
                      ),
                    ],
                  ),
                );
              }),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _heroPlaceholder() {
    return Container(
      height: 190,
      width: double.infinity,
      color: Colors.green.shade50,
      child: const Icon(Icons.park, size: 84, color: Color(0xFF1B5E20)),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(
              '$label:',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }
}

class LiveScannerScreen extends StatefulWidget {
  const LiveScannerScreen({super.key});

  @override
  State<LiveScannerScreen> createState() => _LiveScannerScreenState();
}

class _LiveScannerScreenState extends State<LiveScannerScreen>
    with WidgetsBindingObserver {
  final OfflinePlantClassifier _classifier = OfflinePlantClassifier();
  final ImagePicker _picker = ImagePicker();
  CameraController? _cameraController;
  CameraDescription? _activeCamera;

  bool _cameraReady = false;
  bool _isLiveScanning = true;
  bool _isProcessingFrame = false;
  bool _isAiBoosting = false;
  bool _torchOn = false;
  DateTime _lastInference = DateTime.fromMillisecondsSinceEpoch(0);

  String _statusText = '';
  List<ScanPrediction> _predictions = [];

  @override
  void initState() {
    super.initState();
    _statusText = AppStrings.t('scanner_starting');
    WidgetsBinding.instance.addObserver(this);
    _setupScanner();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopStreamQuietly();
    _cameraController?.dispose();
    _classifier.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) return;
    if (state == AppLifecycleState.inactive) {
      _stopStreamQuietly();
      controller.dispose();
      _cameraController = null;
      if (mounted) setState(() => _cameraReady = false);
    } else if (state == AppLifecycleState.resumed) {
      _initCamera();
    }
  }

  Future<void> _setupScanner() async {
    await Future.wait([
      _classifier.initialize(),
      _initCamera(),
    ]);
    if (!mounted) return;
    setState(() {
      if (_classifier.isReady) {
        _statusText =
            '${AppStrings.t('scanner_ready')} (${_classifier.labelCount})';
      } else {
        _statusText = _classifier.loadError ?? AppStrings.t('scanner_ready');
      }
    });
  }

  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (mounted) {
          setState(() => _statusText = 'No camera detected on this device.');
        }
        return;
      }

      _activeCamera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      final controller = CameraController(
        _activeCamera!,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid
            ? ImageFormatGroup.yuv420
            : ImageFormatGroup.bgra8888,
      );

      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }

      _cameraController = controller;
      setState(() => _cameraReady = true);
      await _startLiveStream();
    } catch (e) {
      if (mounted) {
        setState(() {
          _cameraReady = false;
          _statusText = 'Camera permission needed or unavailable: $e';
        });
      }
    }
  }

  Future<void> _startLiveStream() async {
    final controller = _cameraController;
    if (controller == null ||
        !controller.value.isInitialized ||
        controller.value.isStreamingImages) {
      return;
    }
    try {
      await controller.startImageStream(_onCameraFrame);
    } catch (_) {}
  }

  Future<void> _stopStreamQuietly() async {
    final controller = _cameraController;
    if (controller != null &&
        controller.value.isInitialized &&
        controller.value.isStreamingImages) {
      try {
        await controller.stopImageStream();
      } catch (_) {}
    }
  }

  void _onCameraFrame(CameraImage image) {
    if (!_isLiveScanning ||
        _isProcessingFrame ||
        _isAiBoosting ||
        !_classifier.isReady) {
      return;
    }

    final now = DateTime.now();
    if (now.difference(_lastInference).inMilliseconds < 850) return;

    _isProcessingFrame = true;
    _lastInference = now;

    try {
      final rotation = _activeCamera?.sensorOrientation ?? 90;
      final preds = _classifier.classifyCameraImage(image, rotation);
      if (mounted && !_isAiBoosting) {
        setState(() {
          if (preds.isNotEmpty) {
            _predictions = preds;
            _statusText = AppStrings.t('scanner_live_found');
          }
        });
      }
    } catch (_) {
    } finally {
      _isProcessingFrame = false;
    }
  }

  Future<void> _toggleTorch() async {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) return;
    try {
      final next = !_torchOn;
      await controller.setFlashMode(next ? FlashMode.torch : FlashMode.off);
      if (mounted) setState(() => _torchOn = next);
    } catch (_) {}
  }

  Future<void> _runOnlineDeepScanFromCamera() async {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized || _isAiBoosting) {
      return;
    }

    setState(() {
      _isAiBoosting = true;
      _statusText = AppStrings.t('scanner_boosting');
    });

    try {
      await _stopStreamQuietly();
      final xfile = await controller.takePicture();
      final file = File(xfile.path);

      final onlinePreds = await _callGeminiWorker(file);
      if (!mounted) return;

      if (onlinePreds.isNotEmpty) {
        setState(() {
          _predictions = onlinePreds;
          _isLiveScanning = false;
          _statusText = AppStrings.t('scanner_gemini_done');
        });
      } else {
        final offlinePreds = await _classifier.classifyImageFile(file);
        if (!mounted) return;
        setState(() {
          if (offlinePreds.isNotEmpty) _predictions = offlinePreds;
          _statusText = AppStrings.t('scanner_offline_fallback');
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _statusText = AppStrings.t('scanner_offline_fallback'));
      }
    } finally {
      if (mounted) {
        setState(() => _isAiBoosting = false);
        if (_isLiveScanning) {
          await _startLiveStream();
        }
      }
    }
  }

  Future<void> _scanFromGallery() async {
    if (_isAiBoosting) return;
    await _stopStreamQuietly();

    final XFile? picked = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 1024,
    );

    if (picked == null) {
      if (_isLiveScanning) await _startLiveStream();
      return;
    }

    final file = File(picked.path);
    setState(() {
      _isAiBoosting = true;
      _isLiveScanning = false;
      _statusText = AppStrings.t('scanner_boosting');
    });

    final offlinePreds = await _classifier.classifyImageFile(file);
    if (mounted && offlinePreds.isNotEmpty) {
      setState(() => _predictions = offlinePreds);
    }

    final onlinePreds = await _callGeminiWorker(file);
    if (!mounted) return;
    setState(() {
      _isAiBoosting = false;
      if (onlinePreds.isNotEmpty) {
        _predictions = onlinePreds;
        _statusText = AppStrings.t('scanner_gemini_done');
      } else if (offlinePreds.isNotEmpty) {
        _statusText = AppStrings.t('scanner_offline_fallback');
      } else {
        _statusText = AppStrings.t('no_results');
      }
    });
  }

  Future<List<ScanPrediction>> _callGeminiWorker(File imageFile) async {
    try {
      final bytes = await imageFile.readAsBytes();
      final isPng = imageFile.path.toLowerCase().endsWith('.png');
      final response = await http
          .post(
            Uri.parse(_scannerWorkerUrl),
            headers: const {'Content-Type': 'application/json'},
            body: json.encode({
              'imageBase64': base64Encode(bytes),
              'mimeType': isPng ? 'image/png' : 'image/jpeg',
              'organ': 'auto',
              'language': AppStrings.current.englishName,
            }),
          )
          .timeout(const Duration(seconds: 25));

      if (response.statusCode != 200) return [];
      final data = json.decode(response.body);
      if (data is! Map || data['isPlant'] == false) return [];
      final rawList = (data['results'] as List?) ?? [];

      final out = <ScanPrediction>[];
      for (final item in rawList) {
        if (item is! Map) continue;
        final sci = item['scientificName']?.toString().trim() ?? '';
        final common = item['commonName']?.toString().trim() ?? '';
        if (sci.isEmpty && common.isEmpty) continue;
        out.add(ScanPrediction(
          commonName: common.isNotEmpty ? common : sci,
          scientificName: sci.isNotEmpty ? sci : common,
          confidence: _asInt(item['confidence'], 80).toDouble(),
          source: 'Gemini AI',
          family: item['family']?.toString(),
          genus: item['genus']?.toString(),
          order: item['order']?.toString(),
          shortInfo: item['shortInfo']?.toString(),
        ));
      }
      return out;
    } catch (_) {
      return [];
    }
  }

  Future<void> _openPrediction(ScanPrediction pred) async {
    await _stopStreamQuietly();
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TreeDetailScreen(
          tree: TreeItem(
            title: pred.commonName,
            scientificName: pred.scientificName,
            subtitle: pred.shortInfo ?? '',
            family: pred.family,
            genus: pred.genus,
            order: pred.order,
          ),
        ),
      ),
    );
    if (mounted && _isLiveScanning) {
      await _startLiveStream();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          if (_cameraReady && _cameraController != null)
            SizedBox.expand(
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: _cameraController!.value.previewSize?.height ?? 720,
                  height: _cameraController!.value.previewSize?.width ?? 1280,
                  child: CameraPreview(_cameraController!),
                ),
              ),
            )
          else
            const Center(
              child: CircularProgressIndicator(color: Colors.greenAccent),
            ),

          IgnorePointer(
            child: Center(
              child: Container(
                width: 240,
                height: 240,
                decoration: BoxDecoration(
                  border: Border.all(
                    color: _isLiveScanning
                        ? const Color.fromRGBO(105, 240, 174, 0.85)
                        : Colors.white54,
                    width: 2.5,
                  ),
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
            ),
          ),

          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: Colors.black54,
                    child: IconButton(
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _isLiveScanning
                                ? Icons.offline_bolt
                                : Icons.pause_circle,
                            color: _isLiveScanning
                                ? Colors.greenAccent
                                : Colors.amberAccent,
                            size: 18,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              _isLiveScanning
                                  ? AppStrings.t('live_offline_badge')
                                  : AppStrings.t('paused_badge'),
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  CircleAvatar(
                    backgroundColor: Colors.black54,
                    child: IconButton(
                      icon: Icon(
                        _torchOn ? Icons.flash_on : Icons.flash_off,
                        color: _torchOn ? Colors.amber : Colors.white,
                      ),
                      onPressed: _toggleTorch,
                    ),
                  ),
                  const SizedBox(width: 8),
                  CircleAvatar(
                    backgroundColor: Colors.black54,
                    child: IconButton(
                      icon: Icon(
                        _isLiveScanning ? Icons.pause : Icons.play_arrow,
                        color: Colors.white,
                      ),
                      onPressed: () async {
                        final next = !_isLiveScanning;
                        setState(() => _isLiveScanning = next);
                        if (next) {
                          await _startLiveStream();
                        } else {
                          await _stopStreamQuietly();
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),

          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 20),
              decoration: const BoxDecoration(
                color: Color.fromRGBO(0, 0, 0, 0.84),
                borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        if (_isAiBoosting)
                          const Padding(
                            padding: EdgeInsets.only(right: 10),
                            child: SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.greenAccent,
                              ),
                            ),
                          ),
                        Expanded(
                          child: Text(
                            _statusText,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (_predictions.isNotEmpty)
                      ..._predictions.take(3).map((pred) {
                        final isGemini = pred.source == 'Gemini AI';
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          decoration: BoxDecoration(
                            color: const Color.fromRGBO(255, 255, 255, 0.12),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isGemini
                                  ? const Color.fromRGBO(64, 196, 255, 0.6)
                                  : const Color.fromRGBO(105, 240, 174, 0.45),
                            ),
                          ),
                          child: ListTile(
                            dense: true,
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 2),
                            leading: Container(
                              width: 48,
                              height: 40,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: isGemini
                                    ? Colors.blue.shade900
                                    : const Color(0xFF1B5E20),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '${pred.confidence.toStringAsFixed(0)}%',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            title: Text(
                              pred.commonName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            subtitle: Text(
                              '${pred.source} • ${pred.scientificName}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                            trailing: const Icon(
                              Icons.arrow_forward_ios,
                              color: Colors.white70,
                              size: 14,
                            ),
                            onTap: () => _openPrediction(pred),
                          ),
                        );
                      }),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: ElevatedButton.icon(
                            onPressed: _isAiBoosting
                                ? null
                                : _runOnlineDeepScanFromCamera,
                            icon: const Icon(Icons.auto_awesome),
                            label: Text(AppStrings.t('ai_deep_scan')),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF2E7D32),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _isAiBoosting ? null : _scanFromGallery,
                            icon: const Icon(Icons.photo_library,
                                color: Colors.white),
                            label: Text(AppStrings.t('gallery'),
                                style: const TextStyle(color: Colors.white)),
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Colors.white54),
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
