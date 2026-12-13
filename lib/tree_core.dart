// Botana v4.0.0 — Offline Trees, World Fruits & Vegetables Core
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

const String kAppName = 'Botana';
const String kAppVersion = '4.0.0';

const Map<String, String> kWikiHeaders = {
  'User-Agent': 'BotanaApp/4.0 (Offline Botanical, Fruit & Veg Encyclopedia)',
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

class AppSettings {
  static final ValueNotifier<ThemeMode> themeNotifier =
      ValueNotifier<ThemeMode>(ThemeMode.system);
  static const String _themePrefKey = 'botana_theme_mode_v1';

  static Future<void> loadTheme() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_themePrefKey);
      if (saved == 'dark') {
        themeNotifier.value = ThemeMode.dark;
      } else if (saved == 'light') {
        themeNotifier.value = ThemeMode.light;
      } else {
        themeNotifier.value = ThemeMode.system;
      }
    } catch (_) {}
  }

  static Future<void> setDarkMode(bool isDark) async {
    themeNotifier.value = isDark ? ThemeMode.dark : ThemeMode.light;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_themePrefKey, isDark ? 'dark' : 'light');
    } catch (_) {}
  }
}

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
      'app_title': 'Botana',
      'explore': 'Explore',
      'history': 'History',
      'saved': 'Saved',
      'live_scan': 'Scan',
      'settings': 'Settings',
      'choose_language': 'Language',
      'dark_mode': 'Dark Mode',
      'clear_cache': 'Clear Offline Cache',
      'clear_history': 'Clear Scan History',
      'cache_cleared': 'Offline article cache cleared',
      'history_cleared': 'Scan history cleared',
      'app_version': 'App Version',
      'search_offline_hint': 'Search trees, fruits, vegetables, benefits...',
      'search_wiki_hint': 'Search online encyclopedia...',
      'search_gbif_hint': 'Search scientific species (GBIF)...',
      'mode_offline': 'Offline DB',
      'mode_wiki': 'Online Wiki',
      'mode_gbif': 'Scientific',
      'cat_all': 'All',
      'cat_tree': 'Trees',
      'cat_fruit': 'Fruits',
      'cat_vegetable': 'Vegetables',
      'cat_medicinal': 'Medicinal',
      'offline_ready_prefix': 'Offline Items Ready',
      'loading_offline_db': 'Loading offline encyclopedia...',
      'no_results': 'No matching entries found. Try another name or use Scan.',
      'saved_empty': 'No saved items yet.\nOpen any tree, fruit, or vegetable and tap Bookmark.',
      'history_empty': 'No scan history yet.\nScan any leaf, tree, fruit, or vegetable to log it here.',
      'saved_toast': 'Saved for offline reading',
      'removed_toast': 'Removed from Saved',
      'quick_facts': 'Quick Facts (Offline)',
      'nutrition_title': 'Key Nutrients',
      'benefits_title': 'Benefits (Fayde)',
      'side_effects_title': 'Side Effects & Precautions (Nuksan)',
      'taxonomy': 'Botanical Classification',
      'about_tree': 'Full Information',
      'kingdom': 'Kingdom',
      'order': 'Order',
      'family': 'Family',
      'genus': 'Genus',
      'region': 'Origin',
      'height': 'Plant Size',
      'lifespan': 'Lifespan',
      'uses': 'Uses',
      'native_prefix': 'Origin',
      'live_offline_badge': 'LIVE OFFLINE SCAN',
      'doctor_badge': 'PLANT DOCTOR MODE',
      'paused_badge': 'PAUSED — TAP PLAY',
      'tab_identify': 'Identify',
      'tab_doctor': 'Plant Doctor',
      'ai_deep_scan': 'AI Deep Scan',
      'check_disease': 'Check Plant Health',
      'gallery': 'Gallery',
      'scanner_starting': 'Starting camera & offline AI...',
      'scanner_ready': 'Point camera at any leaf, tree, fruit, or vegetable',
      'doctor_ready': 'Point camera at a leaf or plant & tap Check Plant Health',
      'scanner_live_found': 'Live Offline AI — tap any match for details & benefits',
      'scanner_boosting': 'Analysing with Gemini AI...',
      'scanner_gemini_done': 'AI result ready — tap for full details & benefits',
      'scanner_offline_fallback': 'Offline mode — showing Offline AI analysis',
      'offline_notice': 'Offline mode active: showing local encyclopedia.',
      'health_report': 'Plant Health & Disease Report',
      'symptoms': 'Observed Signs',
      'causes': 'Possible Causes',
      'treatment': 'Care & Treatment',
      'prevention': 'Prevention Tips',
      'tools': 'Tools',
      'tools_hub_title': 'Botana Smart Tools',
      'health_goals': 'Health Goal Finder',
      'health_goals_sub': 'Best foods & cautions for your goal',
      'compare_title': 'Compare (A vs B)',
      'compare_sub': 'Side-by-side nutrition, benefits & cautions',
      'seasonal_title': 'Indian Seasonal Guide',
      'seasonal_sub': 'Best fresh fruits & veggies by season',
      'my_garden': 'My Garden & Care',
      'my_garden_sub': 'Track watering, compost & neem spray',
      'light_meter': 'Sunlight Meter',
      'light_meter_sub': 'Check balcony or room light with camera',
      'daily_quiz': 'Daily Plant Quiz',
      'daily_quiz_sub': '5 daily questions, score & streak',
      'ask_ai_title': 'Ask Botana AI',
      'ask_ai_hint': 'Ask about benefits, diabetes, care, dosage...',
      'ask_ai_sub': 'Instant plant, fruit & veggie Q&A',
      'care_safety_title': 'Care Guide & Safety Badge',
      'share_card': 'Share Card',
      'copy_whatsapp': 'Copy for WhatsApp',
      'copied_toast': 'Copied! Paste directly in WhatsApp',
      'best_choices': 'Best Choices (Faydemand)',
      'avoid_caution': 'Use Caution / Limit (Savdhani)',
      'add_plant': 'Add Plant',
      'watered_today': 'Watered',
      'water_due': 'Water Today!',
      'overdue_days': 'Overdue',
      'sunlight': 'Sunlight',
      'watering': 'Watering',
      'soil': 'Soil',
      'pet_child_safety': 'Pet & Child Safety',
      'season_summer': 'Summer (Garmi)',
      'season_monsoon': 'Monsoon (Barish)',
      'season_winter': 'Winter (Sardi)',
      'season_all': 'Year-Round',
      'quiz_streak': 'Streak',
      'quiz_best': 'Best',
      'quiz_next': 'Next Question',
      'quiz_restart': 'Play New Set',
    },
    'hi': {
      'app_title': 'बोटाना (Botana)',
      'explore': 'खोजें',
      'history': 'हिस्ट्री',
      'saved': 'सेव्ड',
      'live_scan': 'स्कैन',
      'settings': 'सेटिंग्स',
      'choose_language': 'भाषा (Language)',
      'dark_mode': 'डार्क मोड',
      'clear_cache': 'ऑफ़लाइन कैश साफ़ करें',
      'clear_history': 'स्कैन हिस्ट्री साफ़ करें',
      'cache_cleared': 'ऑफ़लाइन कैश साफ़ हो गया',
      'history_cleared': 'स्कैन हिस्ट्री साफ़ हो गई',
      'app_version': 'ऐप वर्ज़न',
      'search_offline_hint': 'पेड़, फल, सब्ज़ी या फ़ायदे खोजें...',
      'search_wiki_hint': 'ऑनलाइन विकिपीडिया में खोजें...',
      'search_gbif_hint': 'वैज्ञानिक नाम से खोजें (GBIF)...',
      'mode_offline': 'ऑफ़लाइन डेटा',
      'mode_wiki': 'ऑनलाइन विकी',
      'mode_gbif': 'वैज्ञानिक',
      'cat_all': 'सभी',
      'cat_tree': 'पेड़',
      'cat_fruit': 'फल',
      'cat_vegetable': 'सब्ज़ियाँ',
      'cat_medicinal': 'औषधीय',
      'offline_ready_prefix': 'ऑफ़लाइन एंट्रीज़ उपलब्ध',
      'loading_offline_db': 'ऑफ़लाइन डेटाबेस लोड हो रहा है...',
      'no_results': 'कोई परिणाम नहीं मिला। दूसरा नाम आज़माएँ या स्कैन करें।',
      'saved_empty': 'अभी कुछ सेव नहीं है।\nकिसी भी पेड़, फल या सब्ज़ी को खोलकर बुकमार्क दबाएँ।',
      'history_empty': 'अभी कोई स्कैन हिस्ट्री नहीं है।\nकिसी भी पत्ती, पेड़, फल या सब्ज़ी को स्कैन करें।',
      'saved_toast': 'ऑफ़लाइन पढ़ने के लिए सेव हो गया',
      'removed_toast': 'सेव सूची से हटाया गया',
      'quick_facts': 'मुख्य जानकारी (ऑफ़लाइन)',
      'nutrition_title': 'पोषक तत्व (Nutrition)',
      'benefits_title': 'फ़ायदे (Benefits)',
      'side_effects_title': 'नुकसान और सावधानियाँ (Side Effects)',
      'taxonomy': 'वनस्पति वर्गीकरण',
      'about_tree': 'पूरी जानकारी',
      'kingdom': 'जगत',
      'order': 'गण',
      'family': 'कुल',
      'genus': 'वंश',
      'region': 'मूल क्षेत्र',
      'height': 'आकार',
      'lifespan': 'आयु',
      'uses': 'उपयोग',
      'native_prefix': 'मूल क्षेत्र',
      'live_offline_badge': 'लाइव ऑफ़लाइन स्कैन',
      'doctor_badge': 'प्लांट डॉक्टर मोड',
      'paused_badge': 'रुका हुआ — प्ले दबाएँ',
      'tab_identify': 'पहचानें',
      'tab_doctor': 'बीमारी जाँच',
      'ai_deep_scan': 'AI डीप स्कैन',
      'check_disease': 'पौधे की बीमारी जाँचें',
      'gallery': 'गैलरी',
      'scanner_starting': 'कैमरा और ऑफ़लाइन AI शुरू हो रहा है...',
      'scanner_ready': 'कैमरा पत्ती, पेड़, फल या सब्ज़ी पर रखें',
      'doctor_ready': 'बीमार पत्ती पर कैमरा रखकर जाँच बटन दबाएँ',
      'scanner_live_found': 'ऑफ़लाइन AI — पूरी जानकारी और फ़ायदे देखने के लिए टैप करें',
      'scanner_boosting': 'Gemini AI से जाँच हो रही है...',
      'scanner_gemini_done': 'AI परिणाम तैयार — पूरी जानकारी के लिए टैप करें',
      'scanner_offline_fallback': 'ऑफ़लाइन मोड — ऑफ़लाइन AI विश्लेषण दिख रहा है',
      'offline_notice': 'ऑफ़लाइन मोड: लोकल डेटाबेस से परिणाम दिख रहे हैं।',
      'health_report': 'पौधे की सेहत और बीमारी रिपोर्ट',
      'symptoms': 'लक्षण',
      'causes': 'संभावित कारण',
      'treatment': 'इलाज और देखभाल',
      'prevention': 'बचाव के उपाय',
      'tools': 'टूल्स',
      'tools_hub_title': 'बोटाना स्मार्ट टूल्स',
      'health_goals': 'हेल्थ गोल फ़ाइंडर',
      'health_goals_sub': 'सेहत के हिसाब से सही फल-सब्ज़ी और सावधानी',
      'compare_title': 'तुलना करें (A vs B)',
      'compare_sub': 'दो फल, सब्ज़ी या पेड़ के फ़ायदे-नुकसान साथ देखें',
      'seasonal_title': 'भारतीय सीज़न गाइड',
      'seasonal_sub': 'गर्मी, बारिश और सर्दी के ताज़ा फल और सब्ज़ियाँ',
      'my_garden': 'मेरा गार्डन (Care)',
      'my_garden_sub': 'पानी, खाद और नीम स्प्रे का हिसाब रखें',
      'light_meter': 'धूप / लाइट मीटर',
      'light_meter_sub': 'कैमरे से कमरे या बालकनी की रोशनी जाँचें',
      'daily_quiz': 'डेली प्लांट क्विज़',
      'daily_quiz_sub': 'रोज़ 5 सवाल, स्कोर और स्ट्रीक',
      'ask_ai_title': 'बोटाना AI से पूछें',
      'ask_ai_hint': 'फ़ायदे, शुगर, देखभाल या इस्तेमाल के बारे में पूछें...',
      'ask_ai_sub': 'पेड़, फल और सब्ज़ी से जुड़े सवालों के जवाब',
      'care_safety_title': 'देखभाल और सुरक्षा (Safety)',
      'share_card': 'शेयर कार्ड',
      'copy_whatsapp': 'WhatsApp के लिए कॉपी करें',
      'copied_toast': 'कॉपी हो गया! अब WhatsApp पर पेस्ट करें',
      'best_choices': 'सबसे फ़ायदेमंद (Best Choices)',
      'avoid_caution': 'सावधानी रखें (Caution)',
      'add_plant': 'पौधा जोड़ें',
      'watered_today': 'पानी दिया',
      'water_due': 'आज पानी दें!',
      'overdue_days': 'देरी हो गई',
      'sunlight': 'धूप',
      'watering': 'पानी',
      'soil': 'मिट्टी',
      'pet_child_safety': 'बच्चों/पालतू सुरक्षा',
      'season_summer': 'गर्मी (Summer)',
      'season_monsoon': 'बारिश (Monsoon)',
      'season_winter': 'सर्दी (Winter)',
      'season_all': 'साल भर',
      'quiz_streak': 'स्ट्रीक',
      'quiz_best': 'बेस्ट',
      'quiz_next': 'अगला सवाल',
      'quiz_restart': 'नया क्विज़ खेलें',
    },
    'zh': {
      'app_title': 'Botana 植物百科',
      'explore': '探索',
      'history': '记录',
      'saved': '收藏',
      'live_scan': '扫描',
      'settings': '设置',
      'choose_language': '语言',
      'dark_mode': '深色模式',
      'clear_cache': '清除离线缓存',
      'clear_history': '清除扫描记录',
      'cat_all': '全部',
      'cat_tree': '树木',
      'cat_fruit': '水果',
      'cat_vegetable': '蔬菜',
      'cat_medicinal': '药用',
      'benefits_title': '功效与益处',
      'side_effects_title': '注意事项与副作用',
      'tab_identify': '识别',
      'tab_doctor': '病害诊断',
      'check_disease': '检测植物健康',
    },
    'es': {
      'app_title': 'Botana',
      'explore': 'Explorar',
      'history': 'Historial',
      'saved': 'Guardados',
      'live_scan': 'Escanear',
      'settings': 'Ajustes',
      'choose_language': 'Idioma',
      'dark_mode': 'Modo oscuro',
      'cat_all': 'Todo',
      'cat_tree': 'Árboles',
      'cat_fruit': 'Frutas',
      'cat_vegetable': 'Verduras',
      'cat_medicinal': 'Medicinal',
      'benefits_title': 'Beneficios',
      'side_effects_title': 'Efectos secundarios y precauciones',
      'tab_identify': 'Identificar',
      'tab_doctor': 'Doctor Planta',
      'check_disease': 'Revisar salud',
    },
    'fr': {
      'app_title': 'Botana',
      'explore': 'Explorer',
      'history': 'Historique',
      'saved': 'Favoris',
      'live_scan': 'Scanner',
      'settings': 'Paramètres',
      'choose_language': 'Langue',
      'dark_mode': 'Mode sombre',
      'cat_all': 'Tout',
      'cat_tree': 'Arbres',
      'cat_fruit': 'Fruits',
      'cat_vegetable': 'Légumes',
      'cat_medicinal': 'Médicinal',
      'benefits_title': 'Bienfaits',
      'side_effects_title': 'Effets secondaires et précautions',
      'tab_identify': 'Identifier',
      'tab_doctor': 'Docteur Plante',
      'check_disease': 'Vérifier la santé',
    },
    'ar': {
      'app_title': 'Botana',
      'explore': 'استكشف',
      'history': 'السجل',
      'saved': 'المحفوظات',
      'live_scan': 'مسح',
      'settings': 'الإعدادات',
      'choose_language': 'اللغة',
      'dark_mode': 'الوضع الداكن',
      'cat_all': 'الكل',
      'cat_tree': 'أشجار',
      'cat_fruit': 'فواكه',
      'cat_vegetable': 'خضروات',
      'cat_medicinal': 'طبي',
      'benefits_title': 'الفوائد',
      'side_effects_title': 'الأضرار والاحتياطات',
      'tab_identify': 'تعرّف',
      'tab_doctor': 'طبيب النبات',
      'check_disease': 'فحص صحة النبات',
    },
    'bn': {
      'app_title': 'Botana',
      'explore': 'খুঁজুন',
      'history': 'ইতিহাস',
      'saved': 'সংরক্ষিত',
      'live_scan': 'স্ক্যান',
      'settings': 'সেটিংস',
      'choose_language': 'ভাষা',
      'dark_mode': 'ডার্ক মোড',
      'cat_all': 'সব',
      'cat_tree': 'গাছ',
      'cat_fruit': 'ফল',
      'cat_vegetable': 'সবজি',
      'cat_medicinal': 'ভেষজ',
      'benefits_title': 'উপকারিতা',
      'side_effects_title': 'অপকারিতা ও সতর্কতা',
      'tab_identify': 'শনাক্তকরণ',
      'tab_doctor': 'রোগ নির্ণয়',
      'check_disease': 'স্বাস্থ্য পরীক্ষা',
    },
    'pt': {
      'app_title': 'Botana',
      'explore': 'Explorar',
      'history': 'Histórico',
      'saved': 'Salvos',
      'live_scan': 'Scanner',
      'settings': 'Configurações',
      'choose_language': 'Idioma',
      'dark_mode': 'Modo escuro',
      'cat_all': 'Tudo',
      'cat_tree': 'Árvores',
      'cat_fruit': 'Frutas',
      'cat_vegetable': 'Vegetais',
      'cat_medicinal': 'Medicinal',
      'benefits_title': 'Benefícios',
      'side_effects_title': 'Efeitos colaterais e precauções',
      'tab_identify': 'Identificar',
      'tab_doctor': 'Doutor Planta',
      'check_disease': 'Verificar saúde',
    },
    'ru': {
      'app_title': 'Botana',
      'explore': 'Обзор',
      'history': 'История',
      'saved': 'Сохранённые',
      'live_scan': 'Сканер',
      'settings': 'Настройки',
      'choose_language': 'Язык',
      'dark_mode': 'Тёмная тема',
      'cat_all': 'Все',
      'cat_tree': 'Деревья',
      'cat_fruit': 'Фрукты',
      'cat_vegetable': 'Овощи',
      'cat_medicinal': 'Лечебные',
      'benefits_title': 'Польза',
      'side_effects_title': 'Вред и противопоказания',
      'tab_identify': 'Определить',
      'tab_doctor': 'Доктор растений',
      'check_disease': 'Проверить здоровье',
    },
    'ur': {
      'app_title': 'Botana',
      'explore': 'تلاش',
      'history': 'تاریخ',
      'saved': 'محفوظ',
      'live_scan': 'اسکین',
      'settings': 'ترتیبات',
      'choose_language': 'زبان',
      'dark_mode': 'ڈارک موڈ',
      'cat_all': 'سب',
      'cat_tree': 'درخت',
      'cat_fruit': 'پھل',
      'cat_vegetable': 'سبزیاں',
      'cat_medicinal': 'ادویاتی',
      'benefits_title': 'فوائد',
      'side_effects_title': 'نقصانات اور احتیاط',
      'tab_identify': 'شناخت',
      'tab_doctor': 'پودوں کا ڈاکٹر',
      'check_disease': 'بیماری کی جانچ',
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
                          : Theme.of(ctx).colorScheme.primaryContainer,
                      foregroundColor: selected
                          ? Colors.white
                          : Theme.of(ctx).colorScheme.onPrimaryContainer,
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

void showSettingsSheet(BuildContext context, {VoidCallback? onHistoryCleared}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) {
      return ValueListenableBuilder<ThemeMode>(
        valueListenable: AppSettings.themeNotifier,
        builder: (_, themeMode, __) {
          final isDark = themeMode == ThemeMode.dark ||
              (themeMode == ThemeMode.system &&
                  Theme.of(ctx).brightness == Brightness.dark);
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
                    child: Row(
                      children: [
                        const Icon(Icons.settings, color: Color(0xFF2E7D32)),
                        const SizedBox(width: 10),
                        Text(
                          AppStrings.t('settings'),
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    secondary: Icon(
                      isDark ? Icons.dark_mode : Icons.light_mode,
                      color: const Color(0xFF2E7D32),
                    ),
                    title: Text(AppStrings.t('dark_mode')),
                    value: isDark,
                    onChanged: (val) => AppSettings.setDarkMode(val),
                  ),
                  ListTile(
                    leading: const Icon(Icons.language, color: Color(0xFF2E7D32)),
                    title: Text(AppStrings.t('choose_language')),
                    subtitle: Text(
                      '${AppStrings.current.nativeName} (${AppStrings.current.englishName})',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      Navigator.pop(ctx);
                      showLanguagePickerSheet(context);
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.cleaning_services_outlined,
                        color: Color(0xFF2E7D32)),
                    title: Text(AppStrings.t('clear_cache')),
                    onTap: () async {
                      await LocalTreeStorage.clearArticleCache();
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(AppStrings.t('cache_cleared'))),
                        );
                      }
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.history_toggle_off,
                        color: Colors.orange),
                    title: Text(AppStrings.t('clear_history')),
                    onTap: () async {
                      await ScanHistoryStorage.clearHistory();
                      onHistoryCleared?.call();
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                              content: Text(AppStrings.t('history_cleared'))),
                        );
                      }
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.eco, color: Color(0xFF2E7D32)),
                    title: Text('$kAppName v$kAppVersion'),
                    subtitle: Text(
                      'Offline DB: ${OfflineTreeDatabase.totalCount} items (Trees, Fruits & Vegetables)',
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

class TreeItem {
  final String title;
  final String scientificName;
  final String subtitle;
  final String category; // 'tree', 'fruit', 'vegetable'
  final bool isMedicinal;
  final String? region;
  final String? height;
  final String? lifespan;
  final String? uses;
  final String? nutrition;
  final String? benefits;
  final String? sideEffects;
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
    this.category = 'tree',
    this.isMedicinal = false,
    this.region,
    this.height,
    this.lifespan,
    this.uses,
    this.nutrition,
    this.benefits,
    this.sideEffects,
    this.offlineSummary,
    this.imageUrl,
    this.assetImage,
    this.localImagePath,
    this.family,
    this.genus,
    this.order,
  });

  String get cacheKey =>
      '${category}_${(scientificName.isNotEmpty ? scientificName : title).toLowerCase().trim()}';

  TreeItem copyWith({
    String? imageUrl,
    String? assetImage,
    String? localImagePath,
    String? benefits,
    String? sideEffects,
    String? nutrition,
    String? category,
  }) =>
      TreeItem(
        title: title,
        scientificName: scientificName,
        subtitle: subtitle,
        category: category ?? this.category,
        isMedicinal: isMedicinal,
        region: region,
        height: height,
        lifespan: lifespan,
        uses: uses,
        nutrition: nutrition ?? this.nutrition,
        benefits: benefits ?? this.benefits,
        sideEffects: sideEffects ?? this.sideEffects,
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
        'category': category,
        'isMedicinal': isMedicinal,
        'region': region,
        'height': height,
        'lifespan': lifespan,
        'uses': uses,
        'nutrition': nutrition,
        'benefits': benefits,
        'sideEffects': sideEffects,
        'offlineSummary': offlineSummary,
        'imageUrl': imageUrl,
        'assetImage': assetImage,
        'localImagePath': localImagePath,
        'family': family,
        'genus': genus,
        'order': order,
      };

  factory TreeItem.fromJson(Map<String, dynamic> m) => TreeItem(
        title: m['title']?.toString() ?? 'Plant',
        scientificName: m['scientificName']?.toString() ?? '',
        subtitle: m['subtitle']?.toString() ?? '',
        category: m['category']?.toString() ?? 'tree',
        isMedicinal: m['isMedicinal'] == true,
        region: m['region']?.toString(),
        height: m['height']?.toString(),
        lifespan: m['lifespan']?.toString(),
        uses: m['uses']?.toString(),
        nutrition: m['nutrition']?.toString(),
        benefits: m['benefits']?.toString(),
        sideEffects: m['sideEffects']?.toString(),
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
      category: 'tree',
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
  static final List<TreeItem> _allItems = [];
  static final List<TreeItem> _enrichedCurated = [];
  static final Map<String, TreeItem> _byKey = {};
  static final Map<String, String> _assetImages = {};
  static bool _loaded = false;
  static Future<void>? _loadingFuture;

  static int get totalCount => _allItems.length;
  static bool get isLoaded => _loaded;

  static String? findAssetImage(String name) =>
      _assetImages[name.toLowerCase().trim()];

  static Future<void> ensureLoaded() {
    if (_loaded) return Future.value();
    _loadingFuture ??= _loadInternal();
    return _loadingFuture!;
  }

  static Future<void> _loadInternal() async {
    _allItems.clear();
    _enrichedCurated.clear();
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

    for (final item in _curatedEncyclopedia) {
      final enriched = _addIfNew(item, allowSameSciIfDifferentCategory: true);
      if (enriched != null) _enrichedCurated.add(enriched);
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

  static TreeItem? _addIfNew(
    TreeItem item, {
    bool allowSameSciIfDifferentCategory = false,
  }) {
    final k1 = item.scientificName.toLowerCase().trim();
    final k2 = item.title.toLowerCase().trim();
    if (k1.isEmpty && k2.isEmpty) return null;
    if (!allowSameSciIfDifferentCategory) {
      if ((k1.isNotEmpty && _byKey.containsKey(k1)) ||
          (k2.isNotEmpty && _byKey.containsKey(k2))) {
        return null;
      }
    } else if (k2.isNotEmpty && _byKey.containsKey(k2)) {
      return null;
    }
    final bundled = item.assetImage ?? _assetImages[k1] ?? _assetImages[k2];
    final enriched =
        bundled != null ? item.copyWith(assetImage: bundled) : item;
    _allItems.add(enriched);
    if (k1.isNotEmpty && !_byKey.containsKey(k1)) _byKey[k1] = enriched;
    if (k2.isNotEmpty) _byKey[k2] = enriched;
    return enriched;
  }

  static TreeItem? findExact(String name) {
    final key = name.toLowerCase().trim();
    if (key.isEmpty) return null;
    final found = _byKey[key];
    if (found != null) return found;
    for (final item in _curatedEncyclopedia) {
      if (item.title.toLowerCase().trim() == key ||
          item.scientificName.toLowerCase().trim() == key) {
        return item;
      }
    }
    return null;
  }

  static bool _matchesCategory(TreeItem item, String filter) {
    if (filter == 'all') return true;
    if (filter == 'medicinal') return item.isMedicinal;
    return item.category == filter;
  }

  static List<TreeItem> get curatedItems => List<TreeItem>.unmodifiable(
      _enrichedCurated.isNotEmpty ? _enrichedCurated : _curatedEncyclopedia);

  static List<TreeItem> get allLoadedItems =>
      List<TreeItem>.unmodifiable(_allItems);

  static List<TreeItem> getFeatured({
    String categoryFilter = 'all',
    int limit = 50,
  }) {
    final filtered = _allItems.where((t) => _matchesCategory(t, categoryFilter));
    return filtered.take(limit).toList();
  }

  static List<TreeItem> search(
    String query, {
    String categoryFilter = 'all',
    int limit = 80,
  }) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) {
      return getFeatured(categoryFilter: categoryFilter, limit: limit);
    }

    final prefixMatches = <TreeItem>[];
    final containsMatches = <TreeItem>[];

    for (final item in _allItems) {
      if (!_matchesCategory(item, categoryFilter)) continue;
      final t = item.title.toLowerCase();
      final s = item.scientificName.toLowerCase();
      if (t.startsWith(q) || s.startsWith(q)) {
        prefixMatches.add(item);
      } else if (t.contains(q) ||
          s.contains(q) ||
          (item.family?.toLowerCase().contains(q) ?? false) ||
          (item.genus?.toLowerCase().contains(q) ?? false) ||
          (item.region?.toLowerCase().contains(q) ?? false) ||
          (item.benefits?.toLowerCase().contains(q) ?? false) ||
          (item.nutrition?.toLowerCase().contains(q) ?? false) ||
          item.subtitle.toLowerCase().contains(q)) {
        containsMatches.add(item);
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

  static String defaultBenefitsFor(TreeItem item) {
    if (item.benefits != null && item.benefits!.trim().isNotEmpty) {
      return item.benefits!;
    }
    if (item.category == 'fruit') {
      return 'Rich in natural vitamins, dietary fibre, hydration, and protective plant antioxidants that support daily energy and immunity.';
    }
    if (item.category == 'vegetable') {
      return 'Provides essential micronutrients, gut-friendly dietary fibre, and low-calorie nourishment for heart and metabolic health.';
    }
    return 'Provides ecological shade, oxygen production, carbon capture, and wildlife habitat. Many tree species also hold traditional forestry or herbal value.';
  }

  static String defaultSideEffectsFor(TreeItem item) {
    if (item.sideEffects != null && item.sideEffects!.trim().isNotEmpty) {
      return item.sideEffects!;
    }
    if (item.category == 'fruit') {
      return 'Eat in balanced portions if managing blood sugar or allergies; wash peels thoroughly before eating and avoid chewing hard seeds/pits.';
    }
    if (item.category == 'vegetable') {
      return 'Wash thoroughly before cooking; excessive raw intake of some vegetables can cause mild bloating or interact with specific medical diets.';
    }
    return 'Do not consume wild leaves, bark, sap, or seeds without verified botanical identification; tree sap or pollen can trigger allergies in sensitive people.';
  }
}

class LocalTreeStorage {
  static const String _favKey = 'saved_favorite_trees_v2';
  static const String _cachePrefix = 'tree_article_cache_v3_';
  static final ValueNotifier<int> favoritesRevisionNotifier =
      ValueNotifier<int>(0);

  static Future<List<TreeItem>> getFavorites() async {
    try {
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
    } catch (_) {
      return [];
    }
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
    favoritesRevisionNotifier.value++;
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

  static Future<void> clearArticleCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final keys =
          prefs.getKeys().where((k) => k.startsWith(_cachePrefix)).toList();
      for (final k in keys) {
        await prefs.remove(k);
      }
    } catch (_) {}
  }
}

class ScanHistoryEntry {
  final String id;
  final String scanType; // 'identify' or 'disease'
  final String title;
  final String scientificName;
  final double confidence;
  final String source;
  final String timestampIso;
  final String? category;
  final String? localImagePath;
  final String? assetImage;
  final String? healthStatus;
  final int? healthScore;
  final String? symptoms;
  final String? causes;
  final String? treatment;
  final String? prevention;

  const ScanHistoryEntry({
    required this.id,
    required this.scanType,
    required this.title,
    required this.scientificName,
    required this.confidence,
    required this.source,
    required this.timestampIso,
    this.category,
    this.localImagePath,
    this.assetImage,
    this.healthStatus,
    this.healthScore,
    this.symptoms,
    this.causes,
    this.treatment,
    this.prevention,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'scanType': scanType,
        'title': title,
        'scientificName': scientificName,
        'confidence': confidence,
        'source': source,
        'timestampIso': timestampIso,
        'category': category,
        'localImagePath': localImagePath,
        'assetImage': assetImage,
        'healthStatus': healthStatus,
        'healthScore': healthScore,
        'symptoms': symptoms,
        'causes': causes,
        'treatment': treatment,
        'prevention': prevention,
      };

  factory ScanHistoryEntry.fromJson(Map<String, dynamic> m) => ScanHistoryEntry(
        id: m['id']?.toString() ?? '',
        scanType: m['scanType']?.toString() ?? 'identify',
        title: m['title']?.toString() ?? 'Scan',
        scientificName: m['scientificName']?.toString() ?? '',
        confidence: (m['confidence'] is num)
            ? (m['confidence'] as num).toDouble()
            : 0.0,
        source: m['source']?.toString() ?? 'Offline AI',
        timestampIso:
            m['timestampIso']?.toString() ?? DateTime.now().toIso8601String(),
        category: m['category']?.toString(),
        localImagePath: m['localImagePath']?.toString(),
        assetImage: m['assetImage']?.toString(),
        healthStatus: m['healthStatus']?.toString(),
        healthScore: m['healthScore'] is num
            ? (m['healthScore'] as num).toInt()
            : null,
        symptoms: m['symptoms']?.toString(),
        causes: m['causes']?.toString(),
        treatment: m['treatment']?.toString(),
        prevention: m['prevention']?.toString(),
      );
}

class ScanHistoryStorage {
  static const String _key = 'botana_scan_history_v1';
  static final ValueNotifier<int> revisionNotifier = ValueNotifier<int>(0);

  static Future<List<ScanHistoryEntry>> getHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(_key) ?? [];
      final out = <ScanHistoryEntry>[];
      for (final s in raw) {
        try {
          final decoded = json.decode(s);
          if (decoded is Map<String, dynamic>) {
            out.add(ScanHistoryEntry.fromJson(decoded));
          }
        } catch (_) {}
      }
      return out;
    } catch (_) {
      return [];
    }
  }

  static Future<void> addEntry(ScanHistoryEntry entry) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = await getHistory();
      list.insert(0, entry);
      if (list.length > 60) {
        list.removeRange(60, list.length);
      }
      await prefs.setStringList(
        _key,
        list.map((e) => json.encode(e.toJson())).toList(),
      );
      revisionNotifier.value++;
    } catch (_) {}
  }

  static Future<void> removeEntry(String id) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = await getHistory();
      list.removeWhere((e) => e.id == id);
      await prefs.setStringList(
        _key,
        list.map((e) => json.encode(e.toJson())).toList(),
      );
      revisionNotifier.value++;
    } catch (_) {}
  }

  static Future<void> clearHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key);
      revisionNotifier.value++;
    } catch (_) {}
  }
}

class DiseaseDiagnosis {
  final String plantName;
  final String diseaseName;
  final String healthStatus; // 'Healthy', 'Mild Stress', 'Disease Risk'
  final int healthScore; // 0-100
  final String symptoms;
  final String causes;
  final String treatment;
  final String prevention;
  final String source;
  final String? localImagePath;

  const DiseaseDiagnosis({
    required this.plantName,
    required this.diseaseName,
    required this.healthStatus,
    required this.healthScore,
    required this.symptoms,
    required this.causes,
    required this.treatment,
    required this.prevention,
    required this.source,
    this.localImagePath,
  });
}

class OfflineDiseaseAnalyzer {
  /// Fast on-device leaf foliage colour & spot analysis when offline.
  static Future<DiseaseDiagnosis> analyzeLeafFile(
    File file, {
    String? detectedPlantName,
  }) async {
    final plantLabel = (detectedPlantName != null &&
            detectedPlantName.trim().isNotEmpty)
        ? detectedPlantName
        : 'Scanned Plant / Leaf';
    try {
      final bytes = await file.readAsBytes();
      final decoded = img.decodeImage(bytes);
      if (decoded == null) {
        return _fallbackResult(plantLabel, file.path);
      }
      final oriented = img.bakeOrientation(decoded);
      final small = img.copyResizeCropSquare(oriented, size: 128);

      int total = 0;
      int healthyGreen = 0;
      int yellowChlorosis = 0;
      int brownBlight = 0;
      int darkSpot = 0;
      int palePowdery = 0;

      for (int y = 16; y < 112; y++) {
        for (int x = 16; x < 112; x++) {
          final p = small.getPixel(x, y);
          final r = p.r.toInt();
          final g = p.g.toInt();
          final b = p.b.toInt();
          total++;

          if (g > r + 14 && g > b + 14 && g > 50) {
            healthyGreen++;
          } else if (r > 135 && g > 120 && b < 95 && (r - g).abs() < 45) {
            yellowChlorosis++;
          } else if (r > 85 && g > 45 && g < r - 15 && b < 65) {
            brownBlight++;
          } else if (r < 50 && g < 50 && b < 50) {
            darkSpot++;
          } else if (r > 195 && g > 195 && b > 195) {
            palePowdery++;
          }
        }
      }

      if (total == 0) return _fallbackResult(plantLabel, file.path);

      final greenPct = (healthyGreen * 100.0) / total;
      final yellowPct = (yellowChlorosis * 100.0) / total;
      final brownPct = (brownBlight * 100.0) / total;
      final darkPct = (darkSpot * 100.0) / total;
      final palePct = (palePowdery * 100.0) / total;

      if (brownPct >= 14.0 || (brownPct >= 8.0 && darkPct >= 14.0)) {
        final score = (62 - brownPct.round()).clamp(25, 60);
        return DiseaseDiagnosis(
          plantName: plantLabel,
          diseaseName: 'Leaf Spot / Fungal Blight Risk',
          healthStatus: 'Disease Risk',
          healthScore: score,
          symptoms:
              'Noticeable brown/necrotic patches (${brownPct.toStringAsFixed(0)}%) detected on the foliage.',
          causes:
              'Commonly linked to fungal leaf spot, bacterial blight, overhead watering splash, or severe sunburn.',
          treatment:
              'Prune heavily spotted leaves with clean scissors. Spray diluted cold-pressed Neem oil (5 ml neem oil + 2 ml mild liquid soap in 1 litre water) in the evening every 7 days.',
          prevention:
              'Water directly at the soil base instead of wetting leaves, improve air circulation, and avoid waterlogged pots.',
          source: 'Offline Plant Doctor',
          localImagePath: file.path,
        );
      }

      if (yellowPct >= 16.0) {
        final score = (74 - (yellowPct * 0.7).round()).clamp(40, 72);
        return DiseaseDiagnosis(
          plantName: plantLabel,
          diseaseName: 'Leaf Yellowing (Chlorosis / Nutrient Stress)',
          healthStatus: 'Mild Stress',
          healthScore: score,
          symptoms:
              'Elevated yellowing (${yellowPct.toStringAsFixed(0)}%) detected across the scanned leaf area.',
          causes:
              'Often caused by overwatering/poor drainage, nitrogen or iron deficiency, or root stress.',
          treatment:
              'Check top 2 inches of soil before watering again. Feed balanced vermicompost or organic NPK fertiliser and ensure pot drainage holes are clear.',
          prevention:
              'Maintain a steady watering schedule, provide morning sunlight, and refresh topsoil with compost every 4–6 weeks.',
          source: 'Offline Plant Doctor',
          localImagePath: file.path,
        );
      }

      if (palePct >= 28.0 && greenPct >= 12.0) {
        return DiseaseDiagnosis(
          plantName: plantLabel,
          diseaseName: 'Possible Powdery Mildew / Pale Foliage',
          healthStatus: 'Mild Stress',
          healthScore: 68,
          symptoms:
              'Whitish or pale surface patches (${palePct.toStringAsFixed(0)}%) visible alongside green tissue.',
          causes:
              'Can indicate powdery mildew fungus in humid shaded spots, spider mite stippling, or strong camera glare.',
          treatment:
              'Wipe leaves gently and apply baking soda spray (1 tsp baking soda + 1 litre water + 2 drops mild soap) or neem oil spray in late afternoon.',
          prevention:
              'Move plant to a brighter, breezy spot and avoid overcrowding branches.',
          source: 'Offline Plant Doctor',
          localImagePath: file.path,
        );
      }

      final healthyScore = (76 + (greenPct * 0.35)).round().clamp(78, 96);
      return DiseaseDiagnosis(
        plantName: plantLabel,
        diseaseName: 'Healthy Foliage',
        healthStatus: 'Healthy',
        healthScore: healthyScore,
        symptoms:
            'Predominantly vibrant green leaf colour with minimal brown or yellow stress patches.',
        causes:
            'Good chlorophyll levels, balanced watering, and healthy sunlight exposure.',
        treatment:
            'No chemical treatment needed. Continue regular watering, periodic organic compost, and monthly leaf inspection.',
        prevention:
            'Keep soil well-drained, remove fallen dry leaves, and use preventive neem oil mist once a month during monsoon.',
        source: 'Offline Plant Doctor',
        localImagePath: file.path,
      );
    } catch (_) {
      return _fallbackResult(plantLabel, file.path);
    }
  }

  static DiseaseDiagnosis _fallbackResult(String plantLabel, String path) {
    return DiseaseDiagnosis(
      plantName: plantLabel,
      diseaseName: 'Basic Offline Check',
      healthStatus: 'Mild Stress',
      healthScore: 70,
      symptoms: 'Could not clearly isolate leaf pixels in this lighting.',
      causes: 'Low light, shadow, or busy background.',
      treatment:
          'Retake a close-up photo of a single leaf in bright daylight, or connect to the internet for Gemini AI Plant Doctor diagnosis.',
      prevention:
          'Ensure balanced watering, clean air flow, and periodic organic neem oil care.',
      source: 'Offline Plant Doctor',
      localImagePath: path,
    );
  }
}

const List<TreeItem> _curatedEncyclopedia = [
  TreeItem(
    title: 'Neem',
    scientificName: 'Azadirachta indica',
    subtitle: 'Medicinal evergreen tree native to the Indian subcontinent',
    category: 'tree',
    isMedicinal: true,
    region: 'India & Indian Subcontinent',
    height: '15–20 m (up to 35 m)',
    lifespan: '150–200 years',
    uses: 'Ayurvedic medicine, natural pesticide, neem oil, dental twigs, shade',
    nutrition: 'Azadirachtin, Vitamin E, Fatty Acids, Quercetin, Antioxidants',
    benefits: 'Purifies blood and supports clear skin; strong antibacterial & antifungal action; boosts oral hygiene and immunity; eco-friendly natural pest repellent.',
    sideEffects: 'Neem oil should NOT be ingested (can be toxic, especially to children); avoid medicinal doses during pregnancy or trying to conceive; excess intake may lower blood sugar too much or strain kidneys/liver.',
    offlineSummary: 'Neem is a fast-growing drought-resistant tree in the mahogany family. Its leaves, bark, and seeds contain azadirachtin and nimbin with strong antimicrobial properties.',
    family: 'Meliaceae',
    genus: 'Azadirachta',
    order: 'Sapindales',
  ),
  TreeItem(
    title: 'Banyan',
    scientificName: 'Ficus benghalensis',
    subtitle: 'National tree of India famous for spreading aerial prop roots',
    category: 'tree',
    isMedicinal: true,
    region: 'Indian Subcontinent',
    height: '20–30 m',
    lifespan: '300–500+ years',
    uses: 'Dense shade, wildlife habitat, traditional bark & root remedies',
    nutrition: 'Tannins, Flavonoids, Plant Sterols, Dietary Fibre (figs)',
    benefits: 'Provides cool shade and high oxygen; bark decoction is used in Ayurveda for gum health and managing mild diarrhoea; supports hundreds of bird and insect species.',
    sideEffects: 'Milky white latex sap can irritate sensitive skin or eyes; raw latex should not be consumed without expert guidance; consult a doctor before using bark extracts with diabetes medicines.',
    offlineSummary: 'The Banyan tree grows aerial roots from its branches that anchor into soil and thicken into woody trunks, allowing a single tree to cover acres.',
    family: 'Moraceae',
    genus: 'Ficus',
    order: 'Rosales',
  ),
  TreeItem(
    title: 'Sacred Fig (Peepal)',
    scientificName: 'Ficus religiosa',
    subtitle: 'Long-lived fig tree with heart-shaped drip-tip leaves',
    category: 'tree',
    isMedicinal: true,
    region: 'India, Nepal & Southeast Asia',
    height: '20–30 m',
    lifespan: '900–1,500+ years',
    uses: 'Air purification, bird food, shade, traditional bark remedies',
    nutrition: 'Tannins, Phenols, Calcium, Potassium, Phytosterols',
    benefits: 'Excellent urban shade and air-quality support; bark and leaf extracts are traditionally used for wound care, digestion, and respiratory comfort.',
    sideEffects: 'Sap may trigger mild skin allergies in latex-sensitive people; excess unguided herbal consumption may cause stomach upset or interact with blood-sugar medications.',
    offlineSummary: 'Peepal is a large semi-evergreen tree recognized by its heart-shaped leaves with elongated tips. It provides figs year-round for birds and wildlife.',
    family: 'Moraceae',
    genus: 'Ficus',
    order: 'Rosales',
  ),
  TreeItem(
    title: 'Mango Tree',
    scientificName: 'Mangifera indica',
    subtitle: 'Large tropical fruit tree cultivated across warm climates',
    category: 'tree',
    isMedicinal: false,
    region: 'South Asia (India & Myanmar)',
    height: '15–35 m',
    lifespan: '100–300 years',
    uses: 'Edible sweet fruit, timber, shade, tender culinary & ceremonial leaves',
    nutrition: 'Vitamin C, Vitamin A, Folate, Mangiferin, Potassium',
    benefits: 'Fruits boost immunity, vision, and digestion; young mango leaf tea is rich in mangiferin antioxidants that support metabolic health.',
    sideEffects: 'Sap from mango stems and skin contains urushiol, which can cause contact dermatitis (skin rash); high natural sugar in ripe fruits requires portion control for diabetics.',
    offlineSummary: 'Mango is one of the most cultivated tropical fruit trees in the world, producing dense evergreen shade and vitamin-rich golden fruits.',
    family: 'Anacardiaceae',
    genus: 'Mangifera',
    order: 'Sapindales',
  ),
  TreeItem(
    title: 'Teak (Sagwan)',
    scientificName: 'Tectona grandis',
    subtitle: 'Tropical hardwood prized for water-resistant golden timber',
    category: 'tree',
    isMedicinal: false,
    region: 'India, Myanmar, Thailand & Laos',
    height: '30–40 m',
    lifespan: '100–200 years',
    uses: 'Shipbuilding, luxury furniture, exterior construction, agroforestry',
    nutrition: 'Tectoquinone, Natural Silica, Oleoresins (timber compounds)',
    benefits: 'Extremely durable, termite-resistant sustainable wood; strong long-term carbon sequestration in plantations; leaves used traditionally as natural food wraps and dyes.',
    sideEffects: 'Wood dust during carpentry can cause skin irritation, eye redness, or respiratory allergies (wear a mask while sanding); not an edible plant.',
    offlineSummary: 'Teak is a large deciduous hardwood whose natural oils and silica make its timber naturally resistant to rot, termites, and harsh weather.',
    family: 'Lamiaceae',
    genus: 'Tectona',
    order: 'Lamiales',
  ),
  TreeItem(
    title: 'Indian Sandalwood (Chandan)',
    scientificName: 'Santalum album',
    subtitle: 'Aromatic tree famous for fragrant heartwood oil',
    category: 'tree',
    isMedicinal: true,
    region: 'Southern India & Indonesia',
    height: '4–10 m',
    lifespan: '80–100 years',
    uses: 'Perfumery, essential oil, carving, cooling skincare paste',
    nutrition: 'Alpha-Santalol, Beta-Santalol, Essential Oils',
    benefits: 'Cooling paste soothes sunburn, acne, and prickly heat; calming natural aroma reduces stress and promotes better sleep; mild antiseptic skin properties.',
    sideEffects: 'Pure sandalwood essential oil must always be diluted before skin application to prevent allergic rash; avoid internal ingestion; tree harvesting is strictly regulated in India.',
    offlineSummary: 'Indian Sandalwood is a small evergreen root-hemiparasitic tree that develops prized aromatic heartwood rich in alpha- and beta-santalol.',
    family: 'Santalaceae',
    genus: 'Santalum',
    order: 'Santalales',
  ),
  TreeItem(
    title: 'Jamun (Black Plum)',
    scientificName: 'Syzygium cumini',
    subtitle: 'Evergreen tropical tree bearing tangy purple-black berries',
    category: 'tree',
    isMedicinal: false,
    region: 'Indian Subcontinent & Southeast Asia',
    height: '15–30 m',
    lifespan: '100+ years',
    uses: 'Edible berries, seed powder for blood sugar, durable water-resistant timber',
    nutrition: 'Anthocyanins, Vitamin C, Iron, Potassium, Jamboline',
    benefits: 'Low glycaemic index makes fruit and seed powder helpful for blood sugar management; improves haemoglobin levels and gut digestion; protects heart health.',
    sideEffects: 'Eating too much on an empty stomach may cause acidity or throat irritation; combining heavy seed powder with diabetes drugs can cause low blood sugar (hypoglycaemia).',
    offlineSummary: 'Jamun is a fast-growing evergreen tree with glossy leaves and astringent purple berries packed with anthocyanins.',
    family: 'Myrtaceae',
    genus: 'Syzygium',
    order: 'Myrtales',
  ),
  TreeItem(
    title: 'Tamarind (Imli)',
    scientificName: 'Tamarindus indica',
    subtitle: 'Spreading tree producing sweet-tangy brown pods',
    category: 'tree',
    isMedicinal: false,
    region: 'Tropical Africa & India',
    height: '12–24 m',
    lifespan: '150–200 years',
    uses: 'Culinary pulp, digestive drinks, shade avenues, hardwood timber',
    nutrition: 'Magnesium, Potassium, Iron, Vitamin B1, Tartaric Acid, Fibre',
    benefits: 'Supports smooth digestion and acts as a gentle natural laxative; rich in antioxidants that support heart health and help regulate cholesterol.',
    sideEffects: 'High acidity can wear down tooth enamel or worsen acid reflux; excessive intake may interact with blood-thinning medicines like aspirin or cause loose stools.',
    offlineSummary: 'Tamarind is a wind-resistant tree with feathery pinnate leaves and tangy brown pods rich in tartaric acid and polyphenols.',
    family: 'Fabaceae',
    genus: 'Tamarindus',
    order: 'Fabales',
  ),
  TreeItem(
    title: 'Gulmohar (Flame Tree)',
    scientificName: 'Delonix regia',
    subtitle: 'Ornamental umbrella-shaped tree with fiery scarlet flowers',
    category: 'tree',
    isMedicinal: false,
    region: 'Madagascar (widely grown in India)',
    height: '10–15 m',
    lifespan: '40–60 years',
    uses: 'Ornamental avenues, wide summer shade, urban cooling',
    nutrition: 'Carotenoids, Flavonoids (flowers), Ornamental Shade',
    benefits: 'Provides wide cooling canopy during scorching Indian summers; attracts pollinators and birds; reduces urban heat-island temperatures.',
    sideEffects: 'Shallow spreading roots can lift pavements or pipes if planted too close to buildings; pods and seeds are not meant for human consumption and can upset pets\' stomachs.',
    offlineSummary: 'Gulmohar is famous for its vibrant red-orange blossoms that burst forth in summer above feathery fern-like foliage.',
    family: 'Fabaceae',
    genus: 'Delonix',
    order: 'Fabales',
  ),
  TreeItem(
    title: 'Moringa (Drumstick Tree)',
    scientificName: 'Moringa oleifera',
    subtitle: 'Fast-growing nutrient-rich miracle tree with edible pods and leaves',
    category: 'tree',
    isMedicinal: true,
    region: 'Northern India (Himalayan foothills)',
    height: '8–12 m',
    lifespan: '20–40 years',
    uses: 'Nutritious drumsticks, leaf powder, cooking oil, water-purifying seeds',
    nutrition: 'Vitamin C, Vitamin A, Calcium, Iron, Plant Protein, Potassium',
    benefits: 'Fights anaemia and nutritional deficiencies; strengthens bones and immunity; anti-inflammatory compounds support joint and blood sugar health.',
    sideEffects: 'Avoid moringa root and bark during pregnancy (can trigger uterine contractions); very high doses of leaf powder may cause mild digestive upset or lower blood pressure.',
    offlineSummary: 'Moringa thrives in warm soils and produces vitamin-dense leaves and long green drumsticks widely used in Indian sambar and curries.',
    family: 'Moringaceae',
    genus: 'Moringa',
    order: 'Brassicales',
  ),
  TreeItem(
    title: 'Amla (Indian Gooseberry)',
    scientificName: 'Phyllanthus emblica',
    subtitle: 'Deciduous tree bearing tangy green superfruit rich in Vitamin C',
    category: 'tree',
    isMedicinal: true,
    region: 'India & South Asia',
    height: '8–18 m',
    lifespan: '60–100 years',
    uses: 'Chyawanprash, pickles, hair oil, fresh juice, Triphala',
    nutrition: 'Vitamin C (very high), Tannins, Polyphenols, Fibre, Chromium',
    benefits: 'Powerfully boosts immunity, skin glow, and hair strength; improves iron absorption, digestion, and liver health; helps balance cholesterol.',
    sideEffects: 'High acidity may aggravate severe hyperacidity or sensitive teeth; people with low blood sugar or bleeding disorders should limit concentrated extracts.',
    offlineSummary: 'Amla is a cornerstone of Indian nutrition and Ayurveda, producing translucent green fruits packed with heat-stable Vitamin C and tannins.',
    family: 'Phyllanthaceae',
    genus: 'Phyllanthus',
    order: 'Malpighiales',
  ),
  TreeItem(
    title: 'Bael (Wood Apple)',
    scientificName: 'Aegle marmelos',
    subtitle: 'Thorny sacred tree yielding aromatic hard-shelled summer fruit',
    category: 'tree',
    isMedicinal: true,
    region: 'India, Nepal & Sri Lanka',
    height: '10–15 m',
    lifespan: '100+ years',
    uses: 'Summer sharbat, gut remedies, murabba, sacred leaves',
    nutrition: 'Beta-Carotene, Vitamin C, Tannins, Fibre, Potassium',
    benefits: 'Cools the body in extreme summer heat; relieves constipation (ripe fruit) and helps control diarrhoea/dysentery (unripe pulp); protects stomach lining.',
    sideEffects: 'Overeating ripe bael can cause heaviness or bloating; unripe fruit has high tannins that may worsen constipation; avoid heavy medicinal doses during pregnancy.',
    offlineSummary: 'Bael produces sweet, fragrant golden pulp inside a hard woody shell, prized across India for cooling the body and healing stomach ailments.',
    family: 'Rutaceae',
    genus: 'Aegle',
    order: 'Sapindales',
  ),
  TreeItem(
    title: 'Ashoka Tree',
    scientificName: 'Saraca asoca',
    subtitle: 'Evergreen rainforest tree with fragrant orange-red flower clusters',
    category: 'tree',
    isMedicinal: true,
    region: 'India, Sri Lanka & Myanmar',
    height: '7–10 m',
    lifespan: '80–120 years',
    uses: 'Traditional women\'s health bark remedies, ornamental gardens',
    nutrition: 'Tannins, Flavonoids, Glycosides, Catechins',
    benefits: 'Bark extracts are traditionally valued in Ayurveda for menstrual comfort and skin health; creates cool, fragrant shade in parks.',
    sideEffects: 'Self-medicating with bark extracts during pregnancy or with hormonal conditions is unsafe; always consult a qualified doctor before therapeutic use.',
    offlineSummary: 'True Sita Ashoka is an evergreen shade tree celebrated for its fragrant spring blossoms and traditional bark extracts.',
    family: 'Fabaceae',
    genus: 'Saraca',
    order: 'Fabales',
  ),
  TreeItem(
    title: 'Eucalyptus (Nilgiri)',
    scientificName: 'Eucalyptus globulus',
    subtitle: 'Fast-growing aromatic evergreen tree with oil-rich leaves',
    category: 'tree',
    isMedicinal: true,
    region: 'Australia (widely planted in India)',
    height: '30–55 m',
    lifespan: '100–250 years',
    uses: 'Steam inhalation oil, pain balms, paper pulp, timber',
    nutrition: 'Eucalyptol (1,8-Cineole), Terpenes, Tannins',
    benefits: 'Steam inhalation clears nasal congestion, sinus pressure, and cough; diluted oil soothes sore muscles and acts as a natural insect repellent.',
    sideEffects: 'Eucalyptus oil is TOXIC if swallowed — keep strictly away from children; never apply undiluted oil to the face of infants; monoculture plantations can deplete local groundwater.',
    offlineSummary: 'Eucalyptus trees grow tall rapidly and produce leaves rich in cineole (eucalyptol), widely used for cold relief and decongestant balms.',
    family: 'Myrtaceae',
    genus: 'Eucalyptus',
    order: 'Myrtales',
  ),
  TreeItem(
    title: 'Deodar Cedar',
    scientificName: 'Cedrus deodara',
    subtitle: 'Majestic Himalayan evergreen conifer with drooping branch tips',
    category: 'tree',
    isMedicinal: false,
    region: 'Western Himalayas',
    height: '40–50 m',
    lifespan: '600–1,000 years',
    uses: 'Aromatic rot-resistant timber, cedarwood essential oil',
    nutrition: 'Himachalol, Cedarwood Essential Oil, Natural Resins',
    benefits: 'Provides durable aromatic timber that repels moths and insects; cedarwood aroma aids relaxation and scalp care when diluted.',
    sideEffects: 'Concentrated cedarwood oil can irritate sensitive skin if undiluted and must never be ingested; avoid essential oil use during pregnancy.',
    offlineSummary: 'Deodar means timber of the gods in Sanskrit. Its blue-green needle clusters dominate temperate Himalayan mountain slopes.',
    family: 'Pinaceae',
    genus: 'Cedrus',
    order: 'Pinales',
  ),
  TreeItem(
    title: 'Giant Sequoia',
    scientificName: 'Sequoiadendron giganteum',
    subtitle: 'World\'s most massive single-stem tree by volume',
    category: 'tree',
    isMedicinal: false,
    region: 'Sierra Nevada, California, USA',
    height: '50–85 m',
    lifespan: '2,000–3,200+ years',
    uses: 'Forest conservation, massive carbon storage, biodiversity',
    nutrition: 'Tannins (bark), Massive Biomass Carbon Storage',
    benefits: 'Stores extraordinary amounts of carbon over millennia; fire-resistant bark protects ancient forest ecosystems and wildlife.',
    sideEffects: 'Endangered species requiring strict conservation; unsuitable for small urban plots due to colossal root and trunk size.',
    offlineSummary: 'Giant Sequoias have thick fire-resistant reddish bark and cones that open after forest fires to release seeds.',
    family: 'Cupressaceae',
    genus: 'Sequoiadendron',
    order: 'Pinales',
  ),
  TreeItem(
    title: 'Coast Redwood',
    scientificName: 'Sequoia sempervirens',
    subtitle: 'Tallest living tree species on Earth, over 115 metres tall',
    category: 'tree',
    isMedicinal: false,
    region: 'Pacific Coast of North America',
    height: '80–115+ m',
    lifespan: '1,200–2,200+ years',
    uses: 'Canopy biodiversity, fog-water capture, sustainable timber',
    nutrition: 'Tannins, Natural Rot-Resistant Heartwood',
    benefits: 'Captures fog moisture to feed forest streams during dry summers; supports rare canopy ecosystems and long-term carbon capture.',
    sideEffects: 'Redwood sawdust can trigger respiratory irritation or asthma flare-ups in woodworkers; requires cool humid coastal climate to thrive.',
    offlineSummary: 'Coast Redwoods absorb coastal fog directly through their needles, growing taller than any other living organism.',
    family: 'Cupressaceae',
    genus: 'Sequoia',
    order: 'Pinales',
  ),
  TreeItem(
    title: 'African Baobab',
    scientificName: 'Adansonia digitata',
    subtitle: 'Iconic water-storing tree with a massive bottle-shaped trunk',
    category: 'tree',
    isMedicinal: false,
    region: 'Sub-Saharan Africa',
    height: '15–25 m',
    lifespan: '1,000–2,500+ years',
    uses: 'Nutrient-dense fruit pulp, bark fibre, water storage, wildlife shelter',
    nutrition: 'Vitamin C (6x orange), Calcium, Potassium, Prebiotic Fibre',
    benefits: 'Baobab fruit powder boosts immunity, gut microbiome health, and steady energy release; leaves are eaten as nutritious greens.',
    sideEffects: 'Very high fibre in baobab powder can cause gas or bloating if introduced suddenly; people with potassium-restricted kidney diets should moderate intake.',
    offlineSummary: 'Known as the Tree of Life, the African Baobab stores thousands of litres of water inside its trunk to survive harsh droughts.',
    family: 'Malvaceae',
    genus: 'Adansonia',
    order: 'Malvales',
  ),
  TreeItem(
    title: 'English Oak',
    scientificName: 'Quercus robur',
    subtitle: 'Classic deciduous hardwood supporting rich woodland biodiversity',
    category: 'tree',
    isMedicinal: false,
    region: 'Europe & Western Asia',
    height: '20–40 m',
    lifespan: '500–1,000 years',
    uses: 'Structural timber, barrels, wildlife acorns, woodland shade',
    nutrition: 'Tannins (bark & acorns), Durable Hardwood',
    benefits: 'Supports vast biodiversity and soil stability; oak bark tea is used externally in traditional herbalism for minor skin soothing.',
    sideEffects: 'Raw acorns and oak leaves contain high tannins that are toxic to humans, dogs, horses, and cattle unless properly leached; oak pollen triggers spring hay fever.',
    offlineSummary: 'English Oak is known for its lobed leaves and acorns; a single mature oak tree supports over 2,000 wildlife species.',
    family: 'Fagaceae',
    genus: 'Quercus',
    order: 'Fagales',
  ),
  TreeItem(
    title: 'Japanese Maple',
    scientificName: 'Acer palmatum',
    subtitle: 'Ornamental palmate-leaved tree famous for fiery autumn colours',
    category: 'tree',
    isMedicinal: false,
    region: 'Japan, Korea & Eastern China',
    height: '6–10 m',
    lifespan: '100+ years',
    uses: 'Landscaping, bonsai art, tranquil shade gardens',
    nutrition: 'Anthocyanins (red leaf pigments), Ornamental Value',
    benefits: 'Ideal compact shade tree for courtyards and bonsai; reduces stress and enhances garden beauty without invasive roots.',
    sideEffects: 'Leaves can scorch in intense hot Indian summer sun without afternoon shade; wilted red maple species leaves can be harmful to grazing horses.',
    offlineSummary: 'Japanese Maple displays delicate star-shaped leaves that transform into scarlet, crimson, and gold every autumn.',
    family: 'Sapindaceae',
    genus: 'Acer',
    order: 'Sapindales',
  ),
  TreeItem(
    title: 'Cherry Blossom (Sakura)',
    scientificName: 'Prunus serrulata',
    subtitle: 'Ornamental flowering cherry renowned for pink spring blooms',
    category: 'tree',
    isMedicinal: false,
    region: 'Japan, Korea & China',
    height: '8–12 m',
    lifespan: '30–60 years',
    uses: 'Ornamental parks, cultural festivals, pollinator nectar, pickled petals',
    nutrition: 'Antioxidants (petals), Pollinator Nectar',
    benefits: 'Supports early-spring bees and pollinators; culinary pickled sakura petals are used lightly in teas and desserts for antioxidants.',
    sideEffects: 'Cherry tree twigs, bark, leaves, and fruit pits contain cyanogenic glycosides (release cyanide if crushed/eaten) — keep seeds and wilted leaves away from kids and pets.',
    offlineSummary: 'Sakura trees burst into clouds of pink and white spring blossoms before their leaves fully emerge.',
    family: 'Rosaceae',
    genus: 'Prunus',
    order: 'Rosales',
  ),
  TreeItem(
    title: 'Coconut Palm',
    scientificName: 'Cocos nucifera',
    subtitle: 'Coastal tropical palm providing water, food, oil, and coir fibre',
    category: 'tree',
    isMedicinal: false,
    region: 'Tropical Coastlines Worldwide',
    height: '15–30 m',
    lifespan: '60–80 years',
    uses: 'Coconut water, cooking oil, edible flesh, coir rope, thatching',
    nutrition: 'Electrolytes (Potassium, Magnesium), MCT Healthy Fats, Fibre, Manganese',
    benefits: 'Tender coconut water rapidly rehydrates and balances electrolytes; virgin coconut oil nourishes skin and hair; flesh supports sustained energy.',
    sideEffects: 'Coconut oil and mature flesh are high in saturated fat and calories — overconsumption can raise LDL cholesterol; people with kidney disease should monitor high potassium in coconut water.',
    offlineSummary: 'Known as Kalpavriksha in India, every part of the Coconut Palm is useful and its buoyant nuts disperse across oceans.',
    family: 'Arecaceae',
    genus: 'Cocos',
    order: 'Arecales',
  ),
  TreeItem(
    title: 'Apple',
    scientificName: 'Malus domestica',
    subtitle: 'Crisp, fibre-rich temperate fruit enjoyed worldwide',
    category: 'fruit',
    isMedicinal: false,
    region: 'Central Asia (grown worldwide)',
    height: '3–10 m tree',
    lifespan: '50–100 years',
    uses: 'Fresh snack, juice, pies, cider, apple cider vinegar',
    nutrition: '52 kcal/100g • Vitamin C, Potassium, Pectin Fibre, Quercetin',
    benefits: 'Supports heart health and lowers LDL cholesterol; pectin feeds healthy gut bacteria; promotes steady blood sugar and weight management.',
    sideEffects: 'Apple seeds contain amygdalin (avoid chewing many seeds); high FODMAPs (fructose & sorbitol) can cause bloating in IBS; wash peels thoroughly to remove wax/pesticides.',
    offlineSummary: 'Apples are among the most widely cultivated fruits on Earth, packed with soluble pectin fibre and quercetin antioxidants in the peel.',
    family: 'Rosaceae',
    genus: 'Malus',
    order: 'Rosales',
  ),
  TreeItem(
    title: 'Banana',
    scientificName: 'Musa acuminata',
    subtitle: 'Creamy tropical energy fruit rich in potassium and vitamin B6',
    category: 'fruit',
    isMedicinal: false,
    region: 'Southeast Asia & India',
    height: '2–6 m herb',
    lifespan: '1–2 years per stem',
    uses: 'Instant energy snack, smoothies, chips, curries (raw banana)',
    nutrition: '89 kcal/100g • Potassium (358 mg), Vitamin B6, Vitamin C, Magnesium, Fibre',
    benefits: 'Prevents muscle cramps and supports healthy blood pressure; gentle on the stomach during acidity or diarrhoea; gives quick pre-workout energy.',
    sideEffects: 'Very ripe bananas are higher in natural sugar (diabetics should eat smaller or slightly green ones); excess intake may cause constipation or excess potassium in kidney disease.',
    offlineSummary: 'Bananas are one of the most affordable and nutritious staple fruits globally, providing quick natural carbohydrates and muscle-friendly electrolytes.',
    family: 'Musaceae',
    genus: 'Musa',
    order: 'Zingiberales',
  ),
  TreeItem(
    title: 'Mango (Fruit)',
    scientificName: 'Mangifera indica',
    subtitle: 'King of Fruits — juicy, sweet tropical stone fruit',
    category: 'fruit',
    isMedicinal: false,
    region: 'India & South Asia',
    height: '15–35 m tree',
    lifespan: '100–300 years',
    uses: 'Fresh slices, aamras, shakes, raw mango panna, pickles, chutneys',
    nutrition: '60 kcal/100g • Vitamin C (36 mg), Vitamin A, Folate, Digestive Enzymes (Amylases)',
    benefits: 'Boosts immunity, eye vision, and glowing skin; natural enzymes help break down food and improve digestion; rich in heart-protective antioxidants.',
    sideEffects: 'High natural sugar and calories when eaten in large quantities (watch portion size in diabetes/weight loss); stem sap near skin can cause lip/mouth allergy in sensitive people.',
    offlineSummary: 'India grows over 1,000 varieties of mango including Alphonso, Kesar, Dasheri, and Langra, celebrated for unmatched aroma and beta-carotene.',
    family: 'Anacardiaceae',
    genus: 'Mangifera',
    order: 'Sapindales',
  ),
  TreeItem(
    title: 'Orange',
    scientificName: 'Citrus sinensis',
    subtitle: 'Juicy citrus fruit famous for immune-boosting Vitamin C',
    category: 'fruit',
    isMedicinal: false,
    region: 'Southern China & Northeast India',
    height: '6–10 m tree',
    lifespan: '50–80 years',
    uses: 'Fresh segments, juice, marmalade, zest flavouring',
    nutrition: '47 kcal/100g • Vitamin C (53 mg), Folate, Potassium, Thiamine, Fibre',
    benefits: 'Strengthens immune defence and collagen for youthful skin; improves plant-iron absorption; flavonoids support healthy blood vessels.',
    sideEffects: 'Citric acid can trigger heartburn/acid reflux and erode tooth enamel if consumed excessively; orange juice spikes sugar faster than eating the whole fibrous fruit.',
    offlineSummary: 'Oranges are global citrus staples loaded with Vitamin C, hesperidin flavonoids, and hydrating natural juice.',
    family: 'Rutaceae',
    genus: 'Citrus',
    order: 'Sapindales',
  ),
  TreeItem(
    title: 'Papaya',
    scientificName: 'Carica papaya',
    subtitle: 'Soft orange tropical fruit containing protein-digesting papain enzyme',
    category: 'fruit',
    isMedicinal: true,
    region: 'Central America (widely grown in India)',
    height: '3–8 m plant',
    lifespan: '4–8 years',
    uses: 'Ripe breakfast fruit, raw papaya salads & curries, meat tenderiser',
    nutrition: '43 kcal/100g • Vitamin C (61 mg), Vitamin A, Folate, Papain Enzyme, Potassium',
    benefits: 'Relieves constipation and bloating rapidly via papain; boosts eye health and skin radiance; anti-inflammatory antioxidants support heart wellness.',
    sideEffects: 'Unripe/semi-ripe papaya contains high latex that can trigger uterine contractions — STRICTLY avoid raw papaya during pregnancy; excess intake may cause loose stools or latex allergy.',
    offlineSummary: 'Papaya is a year-round tropical fruit cherished for easing digestion, brightening skin, and delivering high Vitamin A and C.',
    family: 'Caricaceae',
    genus: 'Carica',
    order: 'Brassicales',
  ),
  TreeItem(
    title: 'Pomegranate (Anar)',
    scientificName: 'Punica granatum',
    subtitle: 'Ruby-red seeded fruit packed with potent punicalagin antioxidants',
    category: 'fruit',
    isMedicinal: true,
    region: 'Iran to Northern India',
    height: '5–8 m shrub/tree',
    lifespan: '50–100+ years',
    uses: 'Fresh arils, juice, raita, salads, dried anardana spice',
    nutrition: '83 kcal/100g • Vitamin C, Vitamin K, Folate, Potassium, Punicalagins, Fibre',
    benefits: 'Helps improve haemoglobin and blood circulation; lowers blood pressure and inflammation; supports joint comfort and memory.',
    sideEffects: 'May interact with blood-thinning and blood-pressure medications (similar to grapefruit); people with low blood pressure or sensitive digestion should avoid excess juice.',
    offlineSummary: 'Pomegranates hold jewel-like arils with antioxidant power higher than green tea, prized for heart, blood, and memory health.',
    family: 'Lythraceae',
    genus: 'Punica',
    order: 'Myrtales',
  ),
  TreeItem(
    title: 'Grapes',
    scientificName: 'Vitis vinifera',
    subtitle: 'Sweet clustered berries rich in heart-healthy resveratrol',
    category: 'fruit',
    isMedicinal: false,
    region: 'Mediterranean & Central Asia',
    height: 'Woody vine',
    lifespan: '30–100 years',
    uses: 'Fresh snack, raisins (kishmish), juice, vinegar',
    nutrition: '69 kcal/100g • Vitamin K, Vitamin C, Resveratrol, Potassium, Copper',
    benefits: 'Protects heart arteries and slows cellular ageing; hydrates the body and supports eye health (lutein & zeaxanthin); boosts brain blood flow.',
    sideEffects: 'High natural sugar when overeaten (especially raisins); whole grapes are a choking hazard for toddlers (always cut lengthwise); wash very well to remove surface pesticide residue; TOXIC to dogs.',
    offlineSummary: 'Green, red, and black grapes offer crisp hydration along with polyphenols concentrated especially in darker grape skins.',
    family: 'Vitaceae',
    genus: 'Vitis',
    order: 'Vitales',
  ),
  TreeItem(
    title: 'Watermelon (Tarbooz)',
    scientificName: 'Citrullus lanatus',
    subtitle: 'Ultra-hydrating 92% water summer melon rich in lycopene',
    category: 'fruit',
    isMedicinal: false,
    region: 'Northeast Africa (grown worldwide)',
    height: 'Trailing vine',
    lifespan: 'Annual',
    uses: 'Chilled summer slices, fresh juice, salads, roasted seeds',
    nutrition: '30 kcal/100g • 92% Water, Lycopene, Vitamin A, Vitamin C, L-Citrulline',
    benefits: 'Prevents summer dehydration and heatstroke; L-citrulline eases post-exercise muscle soreness; lycopene supports heart and skin protection.',
    sideEffects: 'High glycaemic index means diabetics should keep portions small; eating too much at once can cause bloating, gas (high FODMAP), or frequent urination at night.',
    offlineSummary: 'Watermelon is nature\'s ultimate summer coolant, combining refreshing water, electrolytes, lycopene, and L-citrulline.',
    family: 'Cucurbitaceae',
    genus: 'Citrullus',
    order: 'Cucurbitales',
  ),
  TreeItem(
    title: 'Guava (Amrood)',
    scientificName: 'Psidium guajava',
    subtitle: 'Aromatic tropical fruit with 4x more Vitamin C than oranges',
    category: 'fruit',
    isMedicinal: true,
    region: 'Central America (hugely popular in India)',
    height: '3–8 m tree',
    lifespan: '30–40 years',
    uses: 'Fresh with chaat masala, juice, jam, guava leaf tea',
    nutrition: '68 kcal/100g • Vitamin C (228 mg!), Dietary Fibre (5.4 g), Potassium, Folate',
    benefits: 'Dramatically boosts immunity; low glycaemic index makes it one of the best fruits for diabetics; high fibre relieves constipation and aids weight loss.',
    sideEffects: 'Hard seeds can aggravate sensitive stomachs or irritable bowel if not chewed well; eating too much unripe guava may cause mild constipation or throat scratchiness.',
    offlineSummary: 'Guava is a powerhouse low-calorie fruit loaded with soluble fibre, lycopene (pink guava), and extraordinary Vitamin C.',
    family: 'Myrtaceae',
    genus: 'Psidium',
    order: 'Myrtales',
  ),
  TreeItem(
    title: 'Pineapple (Ananas)',
    scientificName: 'Ananas comosus',
    subtitle: 'Tangy tropical fruit containing anti-inflammatory bromelain enzyme',
    category: 'fruit',
    isMedicinal: false,
    region: 'South America (grown in tropics)',
    height: '1–1.5 m plant',
    lifespan: '2–3 years',
    uses: 'Fresh rings, juice, grilled dishes, smoothies',
    nutrition: '50 kcal/100g • Vitamin C (48 mg), Manganese, Bromelain, Vitamin B6',
    benefits: 'Helps digest heavy protein meals; reduces joint inflammation and sinus mucus; manganese strengthens bones and boosts metabolism.',
    sideEffects: 'Bromelain and acidity can cause tongue tingling, mouth sores, or acid reflux; avoid excessive unripe pineapple in early pregnancy; may interact with blood thinners.',
    offlineSummary: 'Pineapple is the only major dietary source of bromelain, a natural enzyme complex that aids protein digestion and reduces swelling.',
    family: 'Bromeliaceae',
    genus: 'Ananas',
    order: 'Poales',
  ),
  TreeItem(
    title: 'Strawberry',
    scientificName: 'Fragaria × ananassa',
    subtitle: 'Bright red fragrant berry low in sugar and high in antioxidants',
    category: 'fruit',
    isMedicinal: false,
    region: 'Europe & Americas (grown worldwide)',
    height: 'Low perennial herb',
    lifespan: '3–5 years',
    uses: 'Fresh berries, smoothies, desserts, jams',
    nutrition: '32 kcal/100g • Vitamin C (59 mg), Manganese, Folate, Anthocyanins, Fibre',
    benefits: 'Supports glowing skin and collagen production; helps lower bad cholesterol and blood pressure; diabetic-friendly sweet treat.',
    sideEffects: 'Common allergen (can trigger hives or mouth itching in sensitive people); often carries pesticide residues so wash thoroughly; oxalates may matter for kidney stone prone individuals.',
    offlineSummary: 'Strawberries are low-calorie, low-glycaemic berries bursting with Vitamin C, anthocyanins, and ellagic acid.',
    family: 'Rosaceae',
    genus: 'Fragaria',
    order: 'Rosales',
  ),
  TreeItem(
    title: 'Blueberry',
    scientificName: 'Vaccinium corymbosum',
    subtitle: 'Brain-boosting deep blue superberry rich in anthocyanins',
    category: 'fruit',
    isMedicinal: false,
    region: 'North America',
    height: '1–4 m shrub',
    lifespan: '20–40 years',
    uses: 'Oatmeal topping, smoothies, snacks, baking',
    nutrition: '57 kcal/100g • Vitamin K, Vitamin C, Manganese, Anthocyanins, Fibre',
    benefits: 'Enhances memory, focus, and healthy brain ageing; lowers oxidative stress and blood pressure; improves insulin sensitivity.',
    sideEffects: 'High Vitamin K can affect blood-thinning medicines like warfarin if eaten in huge fluctuating amounts; overeating can cause mild gas due to fibre.',
    offlineSummary: 'Blueberries are celebrated globally as one of the highest-antioxidant foods, protecting neurons and blood vessels from oxidative stress.',
    family: 'Ericaceae',
    genus: 'Vaccinium',
    order: 'Ericales',
  ),
  TreeItem(
    title: 'Avocado',
    scientificName: 'Persea americana',
    subtitle: 'Creamy nutrient-dense fruit packed with heart-healthy monounsaturated fats',
    category: 'fruit',
    isMedicinal: false,
    region: 'Mexico & Central America',
    height: '10–20 m tree',
    lifespan: '50–100 years',
    uses: 'Toast, guacamole, salads, smoothies, cold-pressed oil',
    nutrition: '160 kcal/100g • Healthy Fats (15 g), Potassium (485 mg), Fibre (7 g), Folate, Vitamin E',
    benefits: 'Raises good HDL cholesterol and protects the heart; helps absorb fat-soluble vitamins from salads; keeps you full longer for weight control; nourishes skin and eyes.',
    sideEffects: 'Calorie-dense (limit to half a fruit daily if cutting calories); people with latex allergy may experience cross-allergy; high FODMAP polyols can trigger bloating in IBS.',
    offlineSummary: 'Unlike sweet fruits, avocado is rich in oleic acid (same healthy fat as olive oil), potassium, and fat-soluble vitamins.',
    family: 'Lauraceae',
    genus: 'Persea',
    order: 'Laurales',
  ),
  TreeItem(
    title: 'Kiwi',
    scientificName: 'Actinidia deliciosa',
    subtitle: 'Tangy emerald-green fruit rich in Vitamin C and sleep-friendly serotonin',
    category: 'fruit',
    isMedicinal: false,
    region: 'China & New Zealand',
    height: 'Woody vine',
    lifespan: '30–50 years',
    uses: 'Fresh scoop, fruit bowls, smoothies, salads',
    nutrition: '61 kcal/100g • Vitamin C (93 mg), Vitamin K, Vitamin E, Potassium, Actinidin',
    benefits: 'Boosts immunity and platelet health; eating 1–2 kiwis before bed can improve sleep quality; relieves chronic constipation naturally.',
    sideEffects: 'Frequently triggers oral allergy syndrome (itchy mouth/lips) in people allergic to latex or birch pollen; oxalates and acidity may bother sensitive mouths or kidney stone patients.',
    offlineSummary: 'Kiwi delivers more Vitamin C per gram than oranges along with actinidin, an enzyme that gently eases digestion and constipation.',
    family: 'Actinidiaceae',
    genus: 'Actinidia',
    order: 'Ericales',
  ),
  TreeItem(
    title: 'Dragon Fruit (Kamalam)',
    scientificName: 'Selenicereus undatus',
    subtitle: 'Vibrant pink cactus fruit with speckled white or magenta flesh',
    category: 'fruit',
    isMedicinal: false,
    region: 'Central America (now widely farmed in India)',
    height: 'Climbing cactus',
    lifespan: '20–30 years',
    uses: 'Fresh cubes, smoothies, colourful salads',
    nutrition: '50 kcal/100g • Magnesium, Iron, Vitamin C, Prebiotic Fibre, Betalains',
    benefits: 'Feeds beneficial gut bacteria and eases constipation; supports healthy haemoglobin and immunity; very hydrating with low sugar load.',
    sideEffects: 'Eating red-fleshed dragon fruit can harmlessly turn urine or stool pinkish-red (do not panic); excess fibre may cause mild bloating; rare allergic reactions possible.',
    offlineSummary: 'Dragon fruit is a refreshing low-calorie superfruit rich in prebiotic oligosaccharides, magnesium, and betalain antioxidants.',
    family: 'Cactaceae',
    genus: 'Selenicereus',
    order: 'Caryophyllales',
  ),
  TreeItem(
    title: 'Lychee (Litchi)',
    scientificName: 'Litchi chinensis',
    subtitle: 'Translucent sweet-floral summer fruit with bumpy red skin',
    category: 'fruit',
    isMedicinal: false,
    region: 'Southern China & Northern India (Bihar)',
    height: '10–15 m tree',
    lifespan: '100+ years',
    uses: 'Chilled summer fruit, juices, mocktails, desserts',
    nutrition: '66 kcal/100g • Vitamin C (72 mg), Copper, Potassium, Polyphenols',
    benefits: 'Refreshes and hydrates in summer heat; boosts immunity and collagen; supports healthy blood flow and energy.',
    sideEffects: 'NEVER eat unripe lychees on an empty stomach (especially children) — contains hypoglycin A/MCPG toxins that can cause dangerous low blood sugar; high sugar for diabetics.',
    offlineSummary: 'Lychee is a prized early-summer delicacy rich in Vitamin C, copper, and oligonol polyphenols for circulation.',
    family: 'Sapindaceae',
    genus: 'Litchi',
    order: 'Sapindales',
  ),
  TreeItem(
    title: 'Jackfruit (Kathal)',
    scientificName: 'Artocarpus heterophyllus',
    subtitle: 'World\'s largest tree-borne fruit — sweet when ripe, meaty when raw',
    category: 'fruit',
    isMedicinal: false,
    region: 'Western Ghats of India',
    height: '10–25 m tree',
    lifespan: '60–100 years',
    uses: 'Ripe sweet bulbs, raw jackfruit curry/biryani, roasted seeds, chips',
    nutrition: '95 kcal/100g • Potassium, Vitamin C, Vitamin B6, Fibre, Plant Protein (seeds)',
    benefits: 'Provides sustained energy, gut-friendly fibre, and immunity support; green jackfruit flour helps lower meal glycaemic load; seeds are rich in protein and iron.',
    sideEffects: 'Ripe jackfruit is heavy to digest and high in sugar — overeating can cause bloating or raise blood sugar; sticky sap can irritate skin; birch-pollen/latex allergy cross-reaction possible.',
    offlineSummary: 'Native to India, jackfruit is both a delicious tropical fruit when ripe and a popular plant-based meat alternative when young and green.',
    family: 'Moraceae',
    genus: 'Artocarpus',
    order: 'Rosales',
  ),
  TreeItem(
    title: 'Fig (Anjeer)',
    scientificName: 'Ficus carica',
    subtitle: 'Honey-sweet pear-shaped fruit prized fresh and dried for bone & gut health',
    category: 'fruit',
    isMedicinal: false,
    region: 'Mediterranean & Western Asia',
    height: '3–10 m tree',
    lifespan: '50–100 years',
    uses: 'Fresh snack, soaked dried anjeer, milkshakes, sweets',
    nutrition: '74 kcal/100g fresh (249 dried) • Calcium, Potassium, Iron, Fibre, Vitamin K',
    benefits: 'Soaked dried figs gently relieve constipation; calcium and potassium strengthen bones and help regulate blood pressure; supports iron levels.',
    sideEffects: 'Dried figs are concentrated in sugar and calories (stick to 2–3 pieces daily); excess intake causes loose stools; sap from fresh fig stems/leaves can irritate skin.',
    offlineSummary: 'Figs are ancient nutritional treasures packed with calcium, potassium, iron, and soluble fibre.',
    family: 'Moraceae',
    genus: 'Ficus',
    order: 'Rosales',
  ),
  TreeItem(
    title: 'Dates (Khajoor)',
    scientificName: 'Phoenix dactylifera',
    subtitle: 'Naturally caramel-sweet desert palm fruit loaded with minerals',
    category: 'fruit',
    isMedicinal: false,
    region: 'Middle East & North Africa',
    height: '15–25 m palm',
    lifespan: '80–100+ years',
    uses: 'Natural sweetener, winter energy snack, milkshakes, laddoos',
    nutrition: '277 kcal/100g • Potassium (696 mg), Magnesium, Iron, Fibre (7 g), Copper',
    benefits: 'Instantly boosts stamina and helps fight iron-deficiency fatigue; improves digestion; supports bone strength and brain function.',
    sideEffects: 'Very high in natural sugars and calories — eating too many can spike blood sugar and cause weight gain (2–3 dates/day is ideal); sticky sugars can promote tooth decay if mouth isn\'t rinsed.',
    offlineSummary: 'Dates deliver rapid wholesome energy, potassium, iron, and antioxidants without refined sugar.',
    family: 'Arecaceae',
    genus: 'Phoenix',
    order: 'Arecales',
  ),
  TreeItem(
    title: 'Peach (Aadoo)',
    scientificName: 'Prunus persica',
    subtitle: 'Velvety stone fruit with sweet fragrant yellow or white flesh',
    category: 'fruit',
    isMedicinal: false,
    region: 'Northwest China & Himalayan regions',
    height: '4–8 m tree',
    lifespan: '15–25 years',
    uses: 'Fresh fruit, smoothies, grilled peaches, jams',
    nutrition: '39 kcal/100g • Vitamin C, Vitamin A, Potassium, Fibre, Chlorogenic Acid',
    benefits: 'Supports healthy eyesight and glowing skin; aids smooth digestion and hydration; helps calm mild inflammation.',
    sideEffects: 'Peach pits contain amygdalin (never crack/eat the inner kernel); fuzzy skin can irritate people with stone-fruit/pollen allergies; high FODMAPs may trigger IBS bloating.',
    offlineSummary: 'Peaches are refreshing summer stone fruits rich in beta-carotene, Vitamin C, and skin-protective antioxidants.',
    family: 'Rosaceae',
    genus: 'Prunus',
    order: 'Rosales',
  ),
  TreeItem(
    title: 'Pear (Nashpati)',
    scientificName: 'Pyrus communis',
    subtitle: 'Crisp juicy pome fruit loaded with gentle gut-friendly fibre',
    category: 'fruit',
    isMedicinal: false,
    region: 'Europe & Temperate Asia',
    height: '6–15 m tree',
    lifespan: '50–100 years',
    uses: 'Fresh fruit with skin, salads, poached desserts',
    nutrition: '57 kcal/100g • Dietary Fibre (3.1 g), Vitamin C, Vitamin K, Copper, Potassium',
    benefits: 'Relieves constipation and feeds good gut bacteria; low glycaemic index supports diabetes control; keeps you full for healthy weight management.',
    sideEffects: 'High fructose and sorbitol content can cause gas, cramping, or diarrhoea in people with IBS or fructose sensitivity.',
    offlineSummary: 'Pears are one of the highest-fibre everyday fruits, especially rich in pectin and anti-inflammatory flavonoids in the peel.',
    family: 'Rosaceae',
    genus: 'Pyrus',
    order: 'Rosales',
  ),
  TreeItem(
    title: 'Plum (Aloobukhara)',
    scientificName: 'Prunus domestica',
    subtitle: 'Sweet-tart purple or red stone fruit (dried as prunes)',
    category: 'fruit',
    isMedicinal: false,
    region: 'Caucasus, Europe & Himalayas',
    height: '5–10 m tree',
    lifespan: '20–40 years',
    uses: 'Fresh fruit, dried prunes, chutneys, juices',
    nutrition: '46 kcal/100g • Vitamin C, Vitamin K, Potassium, Anthocyanins, Sorbitol',
    benefits: 'Strongly relieves constipation (especially prunes); Vitamin K and boron protect bone density; lowers inflammation and supports heart health.',
    sideEffects: 'Eating too many plums or prunes quickly triggers gas, stomach cramps, or diarrhoea due to natural sorbitol; avoid chewing the pit.',
    offlineSummary: 'Plums and prunes are famous for bone protection, polyphenol antioxidants, and natural digestive regularity.',
    family: 'Rosaceae',
    genus: 'Prunus',
    order: 'Rosales',
  ),
  TreeItem(
    title: 'Cherry',
    scientificName: 'Prunus avium',
    subtitle: 'Deep red summer stone fruit rich in natural sleep-supporting melatonin',
    category: 'fruit',
    isMedicinal: false,
    region: 'Europe & Western Asia (Kashmir & Himachal in India)',
    height: '8–15 m tree',
    lifespan: '30–60 years',
    uses: 'Fresh berries, tart cherry juice, desserts',
    nutrition: '63 kcal/100g • Anthocyanins, Melatonin, Vitamin C, Potassium, Fibre',
    benefits: 'Reduces joint inflammation and gout flare-ups; speeds up post-workout muscle recovery; naturally improves sleep duration and quality.',
    sideEffects: 'Never swallow or crush cherry pits (contain cyanogenic compounds); overeating can cause bloating or loose stools due to sorbitol.',
    offlineSummary: 'Sweet and tart cherries are packed with anthocyanins and natural melatonin that soothe muscle pain and support restful sleep.',
    family: 'Rosaceae',
    genus: 'Prunus',
    order: 'Rosales',
  ),
  TreeItem(
    title: 'Lemon (Nimbu)',
    scientificName: 'Citrus limon',
    subtitle: 'Zesty acidic citrus fruit used daily for hydration and immunity',
    category: 'fruit',
    isMedicinal: true,
    region: 'Northeast India & Northern Myanmar',
    height: '3–6 m tree',
    lifespan: '30–50 years',
    uses: 'Nimbu pani, salad dressing, detox water, pickles, marinades',
    nutrition: '29 kcal/100g • Vitamin C (53 mg), Citric Acid, Potassium, Flavonoids',
    benefits: 'Citrate helps prevent calcium kidney stones; boosts Vitamin C immunity and iron absorption from plant foods; refreshes digestion.',
    sideEffects: 'Undiluted lemon juice erodes tooth enamel (always dilute and rinse mouth); can trigger heartburn/acid reflux or irritate mouth ulcers.',
    offlineSummary: 'Lemons are an everyday kitchen superfood loaded with citric acid, Vitamin C, and limonene.',
    family: 'Rutaceae',
    genus: 'Citrus',
    order: 'Sapindales',
  ),
  TreeItem(
    title: 'Custard Apple (Sitaphal)',
    scientificName: 'Annona squamosa',
    subtitle: 'Sweet creamy segmented tropical fruit rich in Vitamin B6 & magnesium',
    category: 'fruit',
    isMedicinal: false,
    region: 'Tropical Americas (widely grown across India)',
    height: '3–6 m tree',
    lifespan: '20–30 years',
    uses: 'Fresh spoonable pulp, rabri, ice cream, shakes',
    nutrition: '94 kcal/100g • Vitamin C, Vitamin B6, Magnesium, Potassium, Iron, Fibre',
    benefits: 'Boosts mood and brain function via Vitamin B6; magnesium relaxes blood vessels for heart health; supports eye and skin wellness.',
    sideEffects: 'Seeds and peel contain toxic annonacin — NEVER chew or swallow the black seeds; high natural sugar and calories require moderation for diabetics.',
    offlineSummary: 'Sitaphal is a beloved Indian autumn fruit with fragrant white custard-like flesh rich in energy, antioxidants, and heart-healthy minerals.',
    family: 'Annonaceae',
    genus: 'Annona',
    order: 'Magnoliales',
  ),
  TreeItem(
    title: 'Sapota (Chikoo)',
    scientificName: 'Manilkara zapota',
    subtitle: 'Sweet brown-skinned tropical fruit with malty grainy flesh',
    category: 'fruit',
    isMedicinal: false,
    region: 'Southern Mexico (widely grown in India)',
    height: '10–20 m tree',
    lifespan: '50–100 years',
    uses: 'Fresh fruit, chikoo milkshake, desserts',
    nutrition: '83 kcal/100g • Dietary Fibre (5.3 g), Vitamin C, Potassium, Iron, Tannins',
    benefits: 'Quick natural energy booster; high fibre eases constipation; antioxidants and tannins support gut health and immunity.',
    sideEffects: 'High calorie and sugar load (limit portions in diabetes/weight loss); eating unripe chikoo causes mouth numbness/throat irritation due to raw latex and tannins; remove hard black seeds.',
    offlineSummary: 'Chikoo is a sweet, iron- and fibre-rich tropical fruit that provides steady energy and soothing digestive support.',
    family: 'Sapotaceae',
    genus: 'Manilkara',
    order: 'Ericales',
  ),
  TreeItem(
    title: 'Passion Fruit',
    scientificName: 'Passiflora edulis',
    subtitle: 'Aromatic purple or yellow vine fruit with tangy crunchy seeds',
    category: 'fruit',
    isMedicinal: false,
    region: 'South America (grown in Northeast & South India)',
    height: 'Climbing vine',
    lifespan: '5–7 years',
    uses: 'Fresh pulp, juices, mocktails, yogurt toppings',
    nutrition: '97 kcal/100g • Fibre (10.4 g!), Vitamin C, Vitamin A, Iron, Potassium',
    benefits: 'Exceptional fibre supports gut health and steady blood sugar; rich antioxidants boost immunity and skin glow; magnesium aids relaxation.',
    sideEffects: 'Unripe purple skins contain cyanogenic glycosides (eat only ripe inner pulp); people with latex allergies may react to passion fruit.',
    offlineSummary: 'Passion fruit packs extraordinary dietary fibre, Vitamin A, and calming plant compounds inside its fragrant golden pulp.',
    family: 'Passifloraceae',
    genus: 'Passiflora',
    order: 'Malpighiales',
  ),
  TreeItem(
    title: 'Starfruit (Kamrakh)',
    scientificName: 'Averrhoa carambola',
    subtitle: 'Crisp five-pointed star-shaped fruit with sweet-tangy flavour',
    category: 'fruit',
    isMedicinal: false,
    region: 'Southeast Asia & India',
    height: '5–10 m tree',
    lifespan: '40+ years',
    uses: 'Fresh slices with salt/chilli, salads, juices, pickles',
    nutrition: '31 kcal/100g • Vitamin C (34 mg), Fibre, Copper, Potassium, Polyphenols',
    benefits: 'Very low calorie and hydrating; boosts immunity and metabolism; high fibre supports healthy digestion.',
    sideEffects: 'CRITICAL WARNING: Contains caramboxin and high oxalates — people with ANY kidney disease MUST STRICTLY AVOID starfruit as it can cause severe neurotoxicity; can also interact with statins.',
    offlineSummary: 'Kamrakh is a low-calorie refreshing fruit rich in Vitamin C and polyphenols, instantly recognizable by its star cross-section.',
    family: 'Oxalidaceae',
    genus: 'Averrhoa',
    order: 'Oxalidales',
  ),
  TreeItem(
    title: 'Durian',
    scientificName: 'Durio zibethinus',
    subtitle: 'Spiky Southeast Asian \'King of Fruits\' with rich custard flesh and strong aroma',
    category: 'fruit',
    isMedicinal: false,
    region: 'Southeast Asia (Malaysia, Thailand, Indonesia)',
    height: '25–40 m tree',
    lifespan: '80–150 years',
    uses: 'Fresh creamy pods, ice creams, pastries, sticky rice',
    nutrition: '147 kcal/100g • Potassium, Vitamin C, Vitamin B6, Healthy Fats, Fibre',
    benefits: 'Provides dense natural energy and mood-lifting tryptophan; supports nerve health, blood pressure balance, and immunity.',
    sideEffects: 'Very high in calories and carbs (easy to overeat); combining durian with alcohol can cause severe nausea, flushing, and heart palpitations due to sulphur compounds blocking alcohol breakdown.',
    offlineSummary: 'Durian is extraordinarily nutrient-dense, delivering healthy fats, B-vitamins, potassium, and tryptophan in rich custard-like pods.',
    family: 'Malvaceae',
    genus: 'Durio',
    order: 'Malvales',
  ),
  TreeItem(
    title: 'Mangosteen',
    scientificName: 'Garcinia mangostana',
    subtitle: 'Purple-rinded \'Queen of Fruits\' with snow-white sweet tangy segments',
    category: 'fruit',
    isMedicinal: false,
    region: 'Southeast Asia (grown in South India)',
    height: '10–25 m tree',
    lifespan: '50–100 years',
    uses: 'Fresh white segments, juices, gourmet desserts',
    nutrition: '73 kcal/100g • Xanthones, Vitamin C, Folate, Manganese, Fibre',
    benefits: 'Powerful anti-inflammatory and antioxidant defence; supports immunity, healthy skin, and balanced blood sugar.',
    sideEffects: 'Concentrated mangosteen rind supplements may slow blood clotting (avoid before surgery or with blood thinners); eat fresh white segments in moderation.',
    offlineSummary: 'Mangosteen is prized for its delicate sweet-tart flavour and rare xanthones — potent anti-inflammatory compounds.',
    family: 'Clusiaceae',
    genus: 'Garcinia',
    order: 'Malpighiales',
  ),
  TreeItem(
    title: 'Rambutan',
    scientificName: 'Nephelium lappaceum',
    subtitle: 'Hairy red tropical fruit with sweet juicy lychee-like flesh',
    category: 'fruit',
    isMedicinal: false,
    region: 'Malaysia & Indonesia (grown in Kerala)',
    height: '12–20 m tree',
    lifespan: '50+ years',
    uses: 'Fresh peeled fruit, salads, jams',
    nutrition: '82 kcal/100g • Vitamin C, Copper, Manganese, Iron, Fibre',
    benefits: 'Boosts immunity and white blood cell production; supports bone strength, red blood cell formation, and digestion.',
    sideEffects: 'Do NOT eat raw rambutan seeds or peel (contain mildly toxic saponins/tannins); high natural sugar in canned syrup varieties.',
    offlineSummary: 'Closely related to lychee, rambutan delivers refreshing hydration, Vitamin C, copper, and manganese.',
    family: 'Sapindaceae',
    genus: 'Nephelium',
    order: 'Sapindales',
  ),
  TreeItem(
    title: 'Apricot (Khubani)',
    scientificName: 'Prunus armeniaca',
    subtitle: 'Golden-orange velvety stone fruit rich in eye-protecting beta-carotene',
    category: 'fruit',
    isMedicinal: false,
    region: 'Central Asia & Ladakh/Himachal',
    height: '5–10 m tree',
    lifespan: '40–60 years',
    uses: 'Fresh fruit, dried khubani, jams, desserts',
    nutrition: '48 kcal/100g • Vitamin A (Beta-Carotene), Vitamin C, Vitamin E, Potassium',
    benefits: 'Protects eyesight and night vision; nourishes skin elasticity; promotes smooth gut digestion and hydration.',
    sideEffects: 'NEVER eat raw bitter apricot kernels (contain high amygdalin/cyanide risk); dried apricots with sulphur dioxide may trigger asthma in sulphite-sensitive people.',
    offlineSummary: 'Apricots are delicate golden stone fruits loaded with Vitamin A, Vitamin E, potassium, and hydrating fibre.',
    family: 'Rosaceae',
    genus: 'Prunus',
    order: 'Rosales',
  ),
  TreeItem(
    title: 'Muskmelon (Kharbuja)',
    scientificName: 'Cucumis melo',
    subtitle: 'Fragrant orange-fleshed summer melon rich in Vitamin A and water',
    category: 'fruit',
    isMedicinal: false,
    region: 'Persia & India',
    height: 'Trailing vine',
    lifespan: 'Annual',
    uses: 'Chilled bowls, shakes, summer salads, roasted magaj seeds',
    nutrition: '34 kcal/100g • 90% Water, Vitamin A, Vitamin C, Potassium, Folate',
    benefits: 'Keeps the body cool and hydrated; supports healthy vision, glowing skin, and blood pressure control; seeds provide protein and healthy fats.',
    sideEffects: 'Wash the netted outer rind thoroughly before cutting to prevent surface bacteria transfer; eating too much chilled melon at night may cause mild bloating in sensitive digestion.',
    offlineSummary: 'Muskmelon (cantaloupe) is a cooling, low-calorie summer fruit bursting with beta-carotene, potassium, and hydration.',
    family: 'Cucurbitaceae',
    genus: 'Cucumis',
    order: 'Cucurbitales',
  ),
  TreeItem(
    title: 'Mulberry (Shahtoot)',
    scientificName: 'Morus alba',
    subtitle: 'Sweet-tart elongated berries rich in iron, Vitamin C, and anthocyanins',
    category: 'fruit',
    isMedicinal: false,
    region: 'China & India',
    height: '10–15 m tree',
    lifespan: '50–100 years',
    uses: 'Fresh berries, dried snacks, jams, herbal leaf tea',
    nutrition: '43 kcal/100g • Iron, Vitamin C (36 mg), Vitamin K, Anthocyanins, Resveratrol',
    benefits: 'Helps boost haemoglobin and energy; supports healthy cholesterol and blood sugar control; protects cells from oxidative ageing.',
    sideEffects: 'Unripe mulberries contain mild hallucinogenic/stomach-irritating sap (eat only fully ripe berries); diabetics on medication should monitor sugar levels if taking mulberry leaf tea.',
    offlineSummary: 'Mulberries grow abundantly in spring across North India and pack impressive iron, resveratrol, and blood-sugar-friendly compounds.',
    family: 'Moraceae',
    genus: 'Morus',
    order: 'Rosales',
  ),
  TreeItem(
    title: 'Grapefruit (Chakotra)',
    scientificName: 'Citrus × paradisi',
    subtitle: 'Large ruby-pink tangy citrus fruit popular for metabolism & immunity',
    category: 'fruit',
    isMedicinal: false,
    region: 'Barbados (hybrid of pomelo & orange)',
    height: '5–10 m tree',
    lifespan: '40–60 years',
    uses: 'Fresh halves, juice, salads',
    nutrition: '42 kcal/100g • Vitamin C, Vitamin A, Lycopene, Potassium, Fibre',
    benefits: 'Supports weight management and insulin sensitivity; boosts immunity and skin health; lowers risk of calcium oxalate kidney stones.',
    sideEffects: 'CRITICAL DRUG INTERACTION: Grapefruit blocks CYP3A4 liver enzymes and dangerously interacts with many statins, blood pressure, heart, and anxiety medications — always check with a doctor.',
    offlineSummary: 'Grapefruit is a low-calorie, Vitamin C- and lycopene-rich citrus fruit known for supporting heart and metabolic health.',
    family: 'Rutaceae',
    genus: 'Citrus',
    order: 'Sapindales',
  ),
  TreeItem(
    title: 'Persimmon (Japani Phal)',
    scientificName: 'Diospyros kaki',
    subtitle: 'Honey-sweet orange autumn fruit rich in beta-carotene and manganese',
    category: 'fruit',
    isMedicinal: false,
    region: 'China & Japan (grown in Himachal/Uttarakhand)',
    height: '6–12 m tree',
    lifespan: '50+ years',
    uses: 'Fresh slices, dried hoshigaki, salads',
    nutrition: '70 kcal/100g • Vitamin A, Vitamin C, Manganese, Fibre, Beta-Carotene',
    benefits: 'Supports sharp vision, immunity, and heart health; lowers inflammation and helps regulate cholesterol.',
    sideEffects: 'NEVER eat unripe astringent persimmons on an empty stomach — high shibuol tannins can clump with stomach acid into hard masses (bezoars) causing stomach pain.',
    offlineSummary: 'Persimmons turn silky sweet when ripe and deliver abundant Vitamin A, Vitamin C, and heart-healthy tannins.',
    family: 'Ebenaceae',
    genus: 'Diospyros',
    order: 'Ericales',
  ),
  TreeItem(
    title: 'Cranberry',
    scientificName: 'Vaccinium macrocarpon',
    subtitle: 'Tart ruby berry renowned for urinary tract and antioxidant support',
    category: 'fruit',
    isMedicinal: true,
    region: 'North America',
    height: 'Low evergreen vine',
    lifespan: '30–50+ years',
    uses: 'Unsweetened juice, dried berries, sauces',
    nutrition: '46 kcal/100g • Vitamin C, Manganese, Proanthocyanidins, Vitamin E',
    benefits: 'Helps prevent recurring urinary tract infections (UTIs); supports oral gum health, gut balance, and heart health.',
    sideEffects: 'High oxalates can increase kidney stone risk if consumed in excess; may interact with warfarin blood thinners; store-bought cranberry juice often contains lots of added sugar.',
    offlineSummary: 'Cranberries contain unique A-type proanthocyanidins (PACs) that help prevent bacteria from sticking to urinary tract walls.',
    family: 'Ericaceae',
    genus: 'Vaccinium',
    order: 'Ericales',
  ),
  TreeItem(
    title: 'Olive',
    scientificName: 'Olea europaea',
    subtitle: 'Mediterranean stone fruit prized for extra-virgin olive oil and healthy fats',
    category: 'fruit',
    isMedicinal: false,
    region: 'Mediterranean Basin',
    height: '8–15 m tree',
    lifespan: '500–2,000+ years',
    uses: 'Extra-virgin olive oil, cured table olives, salads, skincare',
    nutrition: '115 kcal/100g • Oleic Acid (Healthy Fat), Vitamin E, Iron, Polyphenols',
    benefits: 'Strongly protects heart health and lowers chronic inflammation; Vitamin E nourishes skin and brain; supports healthy cholesterol balance.',
    sideEffects: 'Brined/canned table olives are VERY high in sodium (watch intake if you have high blood pressure); raw olives straight off the tree are intensely bitter until cured.',
    offlineSummary: 'Olives are technically fruits rich in monounsaturated oleic acid and oleocanthal, forming the foundation of the heart-healthy Mediterranean diet.',
    family: 'Oleaceae',
    genus: 'Olea',
    order: 'Lamiales',
  ),
  TreeItem(
    title: 'Raspberry',
    scientificName: 'Rubus idaeus',
    subtitle: 'Delicate crimson berry exceptionally high in fibre and low in sugar',
    category: 'fruit',
    isMedicinal: false,
    region: 'Europe & Northern Asia',
    height: '1–2 m bramble',
    lifespan: '10–15 years',
    uses: 'Fresh snacks, yogurt bowls, smoothies, jams',
    nutrition: '52 kcal/100g • Dietary Fibre (6.5 g!), Vitamin C, Manganese, Ellagic Acid',
    benefits: 'Outstanding for blood sugar stability and weight loss; rich antioxidants fight ageing and inflammation; supports gut regularity.',
    sideEffects: 'Tiny seeds can irritate diverticulitis flare-ups in sensitive individuals; contains natural salicylates that rare sensitive people may react to.',
    offlineSummary: 'Raspberries deliver one of the highest fibre-to-sugar ratios of any fruit, packed with ellagic acid and Vitamin C.',
    family: 'Rosaceae',
    genus: 'Rubus',
    order: 'Rosales',
  ),
  TreeItem(
    title: 'Blackberry',
    scientificName: 'Rubus fruticosus',
    subtitle: 'Deep purple-black juicy berry loaded with Vitamin K and anthocyanins',
    category: 'fruit',
    isMedicinal: false,
    region: 'Europe, Asia & Americas',
    height: 'Prickly shrub',
    lifespan: '15–25 years',
    uses: 'Fresh eating, smoothies, pies, jams',
    nutrition: '43 kcal/100g • Fibre (5.3 g), Vitamin C, Vitamin K, Manganese, Anthocyanins',
    benefits: 'Supports brain memory, bone strength, and oral antibacterial health; very low in sugar and friendly for weight control.',
    sideEffects: 'High Vitamin K should be kept consistent if taking warfarin; excess berries can cause mild stomach upset or dark-coloured stools (harmless).',
    offlineSummary: 'Blackberries are dark antioxidant-rich berries offering high fibre, Vitamin C, Vitamin K, and brain-protective polyphenols.',
    family: 'Rosaceae',
    genus: 'Rubus',
    order: 'Rosales',
  ),
  TreeItem(
    title: 'Spinach (Palak)',
    scientificName: 'Spinacia oleracea',
    subtitle: 'Iron- and folate-rich leafy green superfood grown worldwide',
    category: 'vegetable',
    isMedicinal: true,
    region: 'Persia (grown worldwide)',
    height: '30 cm leafy herb',
    lifespan: 'Annual',
    uses: 'Palak paneer, dal palak, salads, green smoothies, soups',
    nutrition: '23 kcal/100g • Vitamin K, Vitamin A, Folate, Iron, Magnesium, Lutein',
    benefits: 'Supports healthy blood, strong bones, and sharp eyesight; natural nitrates help lower blood pressure; boosts energy and skin repair.',
    sideEffects: 'Very high in oxalates — people prone to calcium-oxalate kidney stones should boil/blanch and limit spinach; high Vitamin K interferes with warfarin blood thinners.',
    offlineSummary: 'Spinach is one of the most nutrient-dense leafy greens on Earth, packed with Vitamin K, lutein, folate, nitrates, and plant iron.',
    family: 'Amaranthaceae',
    genus: 'Spinacia',
    order: 'Caryophyllales',
  ),
  TreeItem(
    title: 'Tomato (Tamatar)',
    scientificName: 'Solanum lycopersicum',
    subtitle: 'Juicy red kitchen staple rich in heart-protecting lycopene',
    category: 'vegetable',
    isMedicinal: false,
    region: 'Andes of South America (global staple)',
    height: '1–2 m vine',
    lifespan: 'Annual',
    uses: 'Curries, salads, soups, chutneys, sauces',
    nutrition: '18 kcal/100g • Lycopene, Vitamin C, Potassium, Folate, Vitamin K',
    benefits: 'Cooking tomatoes unlocks lycopene, which protects heart health, prostate wellness, and skin from UV damage; boosts hydration and immunity.',
    sideEffects: 'High acidity can worsen acid reflux/GERD and heartburn; seeds/oxalate may bother some kidney stone patients; green tomato leaves and stems are mildly toxic (never eat).',
    offlineSummary: 'Botanically a fruit and culinarily the world\'s favourite vegetable, tomatoes deliver cooked lycopene, Vitamin C, and potassium.',
    family: 'Solanaceae',
    genus: 'Solanum',
    order: 'Solanales',
  ),
  TreeItem(
    title: 'Potato (Aloo)',
    scientificName: 'Solanum tuberosum',
    subtitle: 'Versatile energy-rich tuber packed with potassium and Vitamin C',
    category: 'vegetable',
    isMedicinal: false,
    region: 'Peru & Bolivia (global staple)',
    height: 'Underground tuber',
    lifespan: 'Annual',
    uses: 'Boiled, roasted, sabzi, parathas, soups, mash',
    nutrition: '77 kcal/100g • Potassium (421 mg), Vitamin C, Vitamin B6, Complex Carbs, Fibre (skin)',
    benefits: 'Provides affordable clean energy and high potassium for blood pressure control; cooled boiled potatoes create gut-healing resistant starch.',
    sideEffects: 'Deep-fried potatoes (fries/chips) add unhealthy trans fats and high calories; high glycaemic index raises blood sugar in diabetics; NEVER eat green or sprouted potatoes (contain toxic solanine).',
    offlineSummary: 'Potatoes are the world\'s #1 non-grain food crop — naturally fat-free and rich in potassium and resistant starch when boiled and cooled.',
    family: 'Solanaceae',
    genus: 'Solanum',
    order: 'Solanales',
  ),
  TreeItem(
    title: 'Onion (Pyaz)',
    scientificName: 'Allium cepa',
    subtitle: 'Aromatic bulb vegetable loaded with quercetin and prebiotic fibres',
    category: 'vegetable',
    isMedicinal: false,
    region: 'Central Asia (global staple)',
    height: 'Underground bulb',
    lifespan: 'Biennial',
    uses: 'Curries, salads, tadka, soups, roasted dishes',
    nutrition: '40 kcal/100g • Quercetin, Vitamin C, Vitamin B6, Prebiotic Inulin, Sulphur Compounds',
    benefits: 'Helps lower inflammation, blood sugar, and bad cholesterol; prebiotics nourish healthy gut flora; boosts immunity and summer heat resilience.',
    sideEffects: 'High FODMAP fructans commonly trigger gas, bloating, and IBS pain; raw onions can worsen acid reflux and cause bad breath; TOXIC to dogs and cats.',
    offlineSummary: 'Onions form the flavour base of Indian and global cooking while delivering sulphur compounds and prebiotic fructans.',
    family: 'Amaryllidaceae',
    genus: 'Allium',
    order: 'Asparagales',
  ),
  TreeItem(
    title: 'Garlic (Lahsun)',
    scientificName: 'Allium sativum',
    subtitle: 'Pungent medicinal bulb rich in immune-boosting allicin',
    category: 'vegetable',
    isMedicinal: true,
    region: 'Central Asia',
    height: 'Bulbous herb',
    lifespan: 'Annual',
    uses: 'Tadka, chutneys, roasted garlic, soups, herbal remedies',
    nutrition: '149 kcal/100g • Allicin, Manganese, Vitamin B6, Vitamin C, Selenium',
    benefits: 'Helps lower blood pressure and LDL cholesterol; strong natural antibacterial & antiviral immunity support; fights colds and oxidative stress.',
    sideEffects: 'Raw garlic on an empty stomach can cause burning acidity, heartburn, or stomach upset; has blood-thinning effects — limit heavy supplements before surgery or with anticoagulants.',
    offlineSummary: 'Crushing fresh garlic activates allicin, a potent sulphur compound celebrated for cardiovascular, antimicrobial, and immune protection.',
    family: 'Amaryllidaceae',
    genus: 'Allium',
    order: 'Asparagales',
  ),
  TreeItem(
    title: 'Ginger (Adrak)',
    scientificName: 'Zingiber officinale',
    subtitle: 'Warming spicy rhizome famous for relieving nausea, cold, and joint pain',
    category: 'vegetable',
    isMedicinal: true,
    region: 'Maritime Southeast Asia & India',
    height: 'Underground rhizome',
    lifespan: 'Perennial',
    uses: 'Masala chai, curries, herbal kadha, stir-fries, pickles',
    nutrition: '80 kcal/100g • Gingerol, Potassium, Magnesium, Vitamin B6, Antioxidants',
    benefits: 'Rapidly calms nausea, motion sickness, and indigestion; soothes sore throat and cold; reduces muscle soreness and arthritis stiffness.',
    sideEffects: 'High doses (>4–5 g/day) can trigger heartburn, acidity, mouth irritation, or loose stools; mild blood-thinning effect requires caution with blood thinners or gallstones.',
    offlineSummary: 'Ginger root contains gingerol and shogaol, bioactive compounds with clinically proven anti-nausea and anti-inflammatory benefits.',
    family: 'Zingiberaceae',
    genus: 'Zingiber',
    order: 'Zingiberales',
  ),
  TreeItem(
    title: 'Carrot (Gajar)',
    scientificName: 'Daucus carota',
    subtitle: 'Crunchy orange/red root vegetable packed with beta-carotene',
    category: 'vegetable',
    isMedicinal: false,
    region: 'Persia & Central Asia',
    height: 'Taproot',
    lifespan: 'Biennial',
    uses: 'Salads, juices, gajar halwa, sabzi, soups',
    nutrition: '41 kcal/100g • Beta-Carotene (Vitamin A), Vitamin K1, Potassium, Biotin, Fibre',
    benefits: 'Protects eye retina and night vision; promotes clear skin and healthy immunity; crunchy fibre supports dental and digestive health.',
    sideEffects: 'Drinking excessive carrot juice daily can harmlessly turn skin yellowish-orange (carotenemia); carrot juice has higher sugar impact than whole crunchy carrots.',
    offlineSummary: 'Carrots are one of the richest natural sources of beta-carotene, which the body converts into Vitamin A for sharp eyesight and glowing skin.',
    family: 'Apiaceae',
    genus: 'Daucus',
    order: 'Apiales',
  ),
  TreeItem(
    title: 'Broccoli',
    scientificName: 'Brassica oleracea var. italica',
    subtitle: 'Cruciferous green superfood loaded with sulforaphane and Vitamin C',
    category: 'vegetable',
    isMedicinal: false,
    region: 'Mediterranean (Italy)',
    height: '60 cm plant',
    lifespan: 'Annual',
    uses: 'Steamed, stir-fries, salads, soups, roasted florets',
    nutrition: '34 kcal/100g • Vitamin C (89 mg), Vitamin K, Folate, Sulforaphane, Fibre',
    benefits: 'Supports liver detoxification, bone density, and heart health; potent antioxidants protect cells and boost immunity; great for weight management.',
    sideEffects: 'Can cause gas and bloating when eaten raw in large amounts; contains goitrogens (cook lightly if you have iodine-deficient hypothyroidism); high Vitamin K interacts with warfarin.',
    offlineSummary: 'Broccoli is packed with sulforaphane, Vitamin C, Vitamin K, and plant fibre — widely studied for detox and cellular protection.',
    family: 'Brassicaceae',
    genus: 'Brassica',
    order: 'Brassicales',
  ),
  TreeItem(
    title: 'Cauliflower (Phool Gobhi)',
    scientificName: 'Brassica oleracea var. botrytis',
    subtitle: 'Low-carb white cruciferous flower head rich in choline and Vitamin C',
    category: 'vegetable',
    isMedicinal: false,
    region: 'Mediterranean & Cyprus (Indian staple)',
    height: '50 cm plant',
    lifespan: 'Annual',
    uses: 'Aloo gobhi, parathas, soups, roasted florets, low-carb rice',
    nutrition: '25 kcal/100g • Vitamin C (48 mg), Vitamin K, Choline, Folate, Fibre',
    benefits: 'Great low-carb option for weight loss and diabetes; choline supports brain memory and liver health; antioxidants reduce inflammation.',
    sideEffects: 'High raffinose and FODMAPs frequently cause gas and bloating; people with thyroid conditions should cook thoroughly rather than eating large amounts raw.',
    offlineSummary: 'Cauliflower offers versatile mild flavour with very few calories, abundant Vitamin C, and brain-supporting choline.',
    family: 'Brassicaceae',
    genus: 'Brassica',
    order: 'Brassicales',
  ),
  TreeItem(
    title: 'Cabbage (Patta Gobhi)',
    scientificName: 'Brassica oleracea var. capitata',
    subtitle: 'Layered leafy cruciferous vegetable supporting gut lining & immunity',
    category: 'vegetable',
    isMedicinal: false,
    region: 'Europe & Mediterranean',
    height: 'Compact leafy head',
    lifespan: 'Biennial',
    uses: 'Stir-fries, coleslaw, parathas, soups, fermented sauerkraut',
    nutrition: '25 kcal/100g • Vitamin C, Vitamin K, Anthocyanins (purple), Fibre, Folate',
    benefits: 'Supports stomach lining healing and healthy digestion; low calorie for weight loss; purple cabbage delivers strong heart-protective antioxidants.',
    sideEffects: 'Raw cabbage can trigger gas, bloating, or IBS discomfort; wash outer leaves carefully and cook well to reduce thyroid goitrogens and surface microbes.',
    offlineSummary: 'Green and purple cabbage are budget-friendly superfoods rich in Vitamin C, Vitamin K, and gut-soothing glutamine.',
    family: 'Brassicaceae',
    genus: 'Brassica',
    order: 'Brassicales',
  ),
  TreeItem(
    title: 'Bitter Gourd (Karela)',
    scientificName: 'Momordica charantia',
    subtitle: 'Bitter ridged green gourd celebrated for blood sugar management',
    category: 'vegetable',
    isMedicinal: true,
    region: 'India & Tropical Asia',
    height: 'Climbing vine',
    lifespan: 'Annual',
    uses: 'Stuffed karela, stir-fry, morning juice, chips',
    nutrition: '17 kcal/100g • Vitamin C, Vitamin A, Folate, Charantin, Zinc, Fibre',
    benefits: 'Helps regulate blood sugar levels naturally; purifies blood and supports liver detox and clear skin; extremely low in calories.',
    sideEffects: 'Excessive karela juice can cause dangerous low blood sugar (especially with diabetes drugs), stomach cramps, or diarrhoea; STRICTLY avoid heavy karela juice/seeds during pregnancy.',
    offlineSummary: 'Karela contains charantin, vicine, and polypeptide-p — plant compounds that mimic insulin and support glucose metabolism.',
    family: 'Cucurbitaceae',
    genus: 'Momordica',
    order: 'Cucurbitales',
  ),
  TreeItem(
    title: 'Bottle Gourd (Lauki / Ghiyas)',
    scientificName: 'Lagenaria siceraria',
    subtitle: 'Cooling 92% water light green gourd prized for heart & gut health',
    category: 'vegetable',
    isMedicinal: true,
    region: 'Africa & India',
    height: 'Climbing vine',
    lifespan: 'Annual',
    uses: 'Light sabzi, dal lauki, raita, halwa, fresh sweet juice',
    nutrition: '14 kcal/100g • 92% Water, Vitamin C, Potassium, Calcium, Soluble Fibre',
    benefits: 'Ideal for weight loss, acidity relief, and summer hydration; gentle on the stomach and supportive for blood pressure and heart health.',
    sideEffects: 'CRITICAL SAFETY RULE: Always taste a tiny piece before juicing — if lauki tastes BITTER, throw it away immediately! Bitter lauki contains toxic cucurbitacins that cause severe vomiting and poisoning.',
    offlineSummary: 'Lauki is one of the lightest, easiest-to-digest Indian vegetables, packed with water, electrolytes, and cooling soluble fibre.',
    family: 'Cucurbitaceae',
    genus: 'Lagenaria',
    order: 'Cucurbitales',
  ),
  TreeItem(
    title: 'Okra (Bhindi / Ladyfinger)',
    scientificName: 'Abelmoschus esculentus',
    subtitle: 'Tender green seed pods rich in cholesterol-binding mucilage fibre',
    category: 'vegetable',
    isMedicinal: false,
    region: 'East Africa & South Asia',
    height: '1–2 m plant',
    lifespan: 'Annual',
    uses: 'Bhindi masala, stuffed bhindi, soups, gumbo',
    nutrition: '33 kcal/100g • Folate, Vitamin C, Vitamin K, Soluble Mucilage Fibre, Magnesium',
    benefits: 'Stabilises blood sugar and helps lower LDL cholesterol; gentle soothing fibre supports gut regularity; rich in folate for pregnancy nutrition.',
    sideEffects: 'Contains oxalates (moderate if prone to kidney stones); high fructans can trigger gas in IBS; Vitamin K may interact with warfarin if eaten in large sudden amounts.',
    offlineSummary: 'Bhindi is a favourite Indian vegetable loaded with folate, Vitamin K, and soluble mucilage fibre that traps cholesterol and slows sugar spikes.',
    family: 'Malvaceae',
    genus: 'Abelmoschus',
    order: 'Malvales',
  ),
  TreeItem(
    title: 'Eggplant (Brinjal / Baingan)',
    scientificName: 'Solanum melongena',
    subtitle: 'Glossy purple vegetable containing brain-protective nasunin',
    category: 'vegetable',
    isMedicinal: false,
    region: 'India & South Asia',
    height: '0.5–1.5 m shrub',
    lifespan: 'Perennial/Annual',
    uses: 'Baingan bharta, bharwa baingan, sambar, grilled slices',
    nutrition: '25 kcal/100g • Nasunin (skin), Manganese, Folate, Potassium, Fibre',
    benefits: 'Supports brain cell health, heart wellness, and weight control; chlorogenic acid helps steady blood sugar.',
    sideEffects: 'Spongy flesh absorbs lots of oil when fried (prefer roasting/bharta); contains oxalates and small amounts of solanine that can rarely irritate nightshade-sensitive people or trigger mild itching.',
    offlineSummary: 'Native to India, brinjal offers low-calorie fibre and nasunin — a rare antioxidant in its purple skin that protects brain cell membranes.',
    family: 'Solanaceae',
    genus: 'Solanum',
    order: 'Solanales',
  ),
  TreeItem(
    title: 'Pumpkin (Kaddu)',
    scientificName: 'Cucurbita moschata',
    subtitle: 'Sweet golden squash brimming with Vitamin A and healthy seeds',
    category: 'vegetable',
    isMedicinal: false,
    region: 'Central America (grown globally)',
    height: 'Spreading vine',
    lifespan: 'Annual',
    uses: 'Khatta-meetha kaddu, soups, sambar, roasted pumpkin seeds',
    nutrition: '26 kcal/100g • Vitamin A (Beta-Carotene), Vitamin C, Potassium, Lutein, Zinc (seeds)',
    benefits: 'Boosts eye vision, immunity, and skin glow; low calorie yet filling for weight control; pumpkin seeds support prostate health and better sleep.',
    sideEffects: 'Overeating cooked pumpkin dishes with heavy jaggery/sugar adds calories; very high beta-carotene intake may cause harmless mild skin yellowing; rare squash allergies exist.',
    offlineSummary: 'Pumpkin is deeply nourishing, easy to digest, and delivers massive beta-carotene while its seeds are rich in zinc and magnesium.',
    family: 'Cucurbitaceae',
    genus: 'Cucurbita',
    order: 'Cucurbitales',
  ),
  TreeItem(
    title: 'Cucumber (Kheera)',
    scientificName: 'Cucumis sativus',
    subtitle: 'Crisp 95% water cooling vegetable for hydration and skin care',
    category: 'vegetable',
    isMedicinal: false,
    region: 'India (Himalayan foothills)',
    height: 'Climbing vine',
    lifespan: 'Annual',
    uses: 'Salads, raita, detox water, cooling eye slices',
    nutrition: '15 kcal/100g • 95% Water, Vitamin K, Potassium, Silica, Antioxidants',
    benefits: 'Rehydrates rapidly in heat; aids weight loss and cools acidity; Vitamin K and silica support healthy bones, hair, and glowing skin.',
    sideEffects: 'Bitter ends/skin contain cucurbitacins that can cause burping, gas, or indigestion (trim ends and peel if bitter or heavily waxed); eating cold cucumber late at night may trigger phlegm in some.',
    offlineSummary: 'Originally domesticated in India over 3,000 years ago, cucumbers deliver instant cooling hydration, silica for skin, and crisp zero-guilt crunch.',
    family: 'Cucurbitaceae',
    genus: 'Cucumis',
    order: 'Cucurbitales',
  ),
  TreeItem(
    title: 'Beetroot (Chukandar)',
    scientificName: 'Beta vulgaris',
    subtitle: 'Deep crimson root rich in stamina-boosting natural nitrates and betalains',
    category: 'vegetable',
    isMedicinal: false,
    region: 'Mediterranean Coast',
    height: 'Taproot',
    lifespan: 'Biennial',
    uses: 'Salads, fresh juice, raita, soups, tikkis',
    nutrition: '43 kcal/100g • Dietary Nitrates, Folate, Manganese, Iron, Betalains',
    benefits: 'Helps lower blood pressure naturally; boosts workout stamina and blood flow; supports liver detox and healthy haemoglobin.',
    sideEffects: 'Harmlessly turns urine/stool pink or red (beeturia); HIGH in oxalates — avoid heavy beetroot juice if prone to kidney stones; may lower blood pressure too much if already low.',
    offlineSummary: 'Beetroot is celebrated by athletes and cardiologists alike for dietary nitrates that widen blood vessels and enhance oxygen delivery.',
    family: 'Amaranthaceae',
    genus: 'Beta',
    order: 'Caryophyllales',
  ),
  TreeItem(
    title: 'Radish (Mooli)',
    scientificName: 'Raphanus sativus',
    subtitle: 'Peppery crunchy winter root aiding digestion and liver health',
    category: 'vegetable',
    isMedicinal: false,
    region: 'Southeast & East Asia',
    height: 'Taproot',
    lifespan: 'Annual',
    uses: 'Salads, mooli paratha, sambar, leafy sabzi',
    nutrition: '16 kcal/100g • Vitamin C, Potassium, Folate, Fibre, Glucosinolates',
    benefits: 'Stimulates bile flow for smooth digestion and relieves bloating; hydrates and supports clear skin and winter immunity; very low calorie.',
    sideEffects: 'Can cause strong gas, burping, or heartburn when eaten raw in large amounts; contains mild goitrogens (moderate raw intake in hypothyroidism); avoid excess if you have gallstones.',
    offlineSummary: 'White and red radishes are crisp low-calorie roots loaded with Vitamin C, digestive enzymes, and liver-supporting sulphur compounds.',
    family: 'Brassicaceae',
    genus: 'Raphanus',
    order: 'Brassicales',
  ),
  TreeItem(
    title: 'Sweet Potato (Shakarkandi)',
    scientificName: 'Ipomoea batatas',
    subtitle: 'Naturally sweet fibre-rich root packed with beta-carotene and Vitamin B6',
    category: 'vegetable',
    isMedicinal: false,
    region: 'Central & South America',
    height: 'Storage root',
    lifespan: 'Perennial vine',
    uses: 'Roasted chaat, boiled snacks, fries, soups',
    nutrition: '86 kcal/100g • Vitamin A, Vitamin C, Manganese, Potassium, Fibre',
    benefits: 'Provides steady long-lasting energy without sharp sugar crashes; boosts eye and immune health; supports healthy gut microbiome.',
    sideEffects: 'High in oxalates (moderate if prone to kidney stones); overeating large portions still contributes significant carbs for strict low-carb or diabetic diets.',
    offlineSummary: 'Unlike regular white potatoes, sweet potatoes offer slow-release complex carbs, abundant Vitamin A, and gut-friendly anthocyanins.',
    family: 'Convolvulaceae',
    genus: 'Ipomoea',
    order: 'Solanales',
  ),
  TreeItem(
    title: 'Bell Pepper (Shimla Mirch)',
    scientificName: 'Capsicum annuum',
    subtitle: 'Crisp sweet green, yellow, and red peppers bursting with Vitamin C',
    category: 'vegetable',
    isMedicinal: false,
    region: 'Mexico & Central America',
    height: '0.5–1 m bush',
    lifespan: 'Annual',
    uses: 'Stir-fries, paneer tikka, salads, pizzas, stuffed peppers',
    nutrition: '31 kcal/100g • Vitamin C (128 mg in red!), Vitamin A, Vitamin B6, Lutein',
    benefits: 'Supercharges immunity, skin collagen, and eye health; enhances iron absorption from meals; very low in calories.',
    sideEffects: 'Green (unripe) peppers are slightly harder to digest and may cause gas or reflux in sensitive stomachs; rare nightshade sensitivity can occur.',
    offlineSummary: 'Red and yellow bell peppers contain nearly 3x the Vitamin C of oranges plus carotenoids like lutein and zeaxanthin.',
    family: 'Solanaceae',
    genus: 'Capsicum',
    order: 'Solanales',
  ),
  TreeItem(
    title: 'Green Peas (Matar)',
    scientificName: 'Pisum sativum',
    subtitle: 'Sweet protein-rich green legume seeds loved in winter curries',
    category: 'vegetable',
    isMedicinal: false,
    region: 'Mediterranean & Middle East',
    height: 'Climbing vine',
    lifespan: 'Annual',
    uses: 'Matar paneer, pulao, soups, parathas, snacks',
    nutrition: '81 kcal/100g • Plant Protein (5.4 g), Fibre (5.7 g), Vitamin C, Vitamin K, Folate',
    benefits: 'Supports muscle repair, steady blood sugar, and heart health; high fibre keeps digestion smooth and curbs hunger.',
    sideEffects: 'Contains fermentable carbs and lectins that can trigger gas and bloating; moderate purine content means gout patients should eat normal portions.',
    offlineSummary: 'Green peas pack impressive plant protein, fibre, Vitamin K, and saponins into tiny sweet pods.',
    family: 'Fabaceae',
    genus: 'Pisum',
    order: 'Fabales',
  ),
  TreeItem(
    title: 'Green Beans (French Beans)',
    scientificName: 'Phaseolus vulgaris',
    subtitle: 'Tender crisp pods rich in folate, silicon, and heart-healthy fibre',
    category: 'vegetable',
    isMedicinal: false,
    region: 'Central & South America',
    height: 'Bush or vine',
    lifespan: 'Annual',
    uses: 'Aloo beans, stir-fries, pulao, salads, soups',
    nutrition: '31 kcal/100g • Vitamin C, Vitamin K, Folate, Silicon, Fibre',
    benefits: 'Gentle on sensitive IBS stomachs; supports bone strength, heart wellness, and healthy pregnancy folate needs.',
    sideEffects: 'NEVER eat raw green beans in large quantities — they contain lectins (phytohaemagglutinin) that cause nausea and stomach upset until cooked.',
    offlineSummary: 'Green beans are light, low-FODMAP everyday pods packed with Vitamin C, Vitamin K, and bone-strengthening silicon.',
    family: 'Fabaceae',
    genus: 'Phaseolus',
    order: 'Fabales',
  ),
  TreeItem(
    title: 'Sweet Corn (Bhutta / Makka)',
    scientificName: 'Zea mays',
    subtitle: 'Golden sweet kernels rich in eye-protecting lutein and zeaxanthin',
    category: 'vegetable',
    isMedicinal: false,
    region: 'Southern Mexico',
    height: '2–3 m grass',
    lifespan: 'Annual',
    uses: 'Roasted bhutta, chaat, soups, salads, makki roti',
    nutrition: '86 kcal/100g • Lutein, Zeaxanthin, Magnesium, Vitamin B1, Insoluble Fibre',
    benefits: 'Protects eyes against age-related macular degeneration; gives quick clean energy; supports gut movement.',
    sideEffects: 'Starchy carbs can raise blood sugar if eaten in large bowls (diabetics should pair with protein/salad); outer cellulose hulls are hard to digest and may cause gas if not chewed well.',
    offlineSummary: 'Sweet corn is a wholesome starchy vegetable providing insoluble fibre, B vitamins, and bright yellow eye antioxidants.',
    family: 'Poaceae',
    genus: 'Zea',
    order: 'Poales',
  ),
  TreeItem(
    title: 'Mushroom',
    scientificName: 'Agaricus bisporus',
    subtitle: 'Umami-rich edible fungus offering Vitamin D, selenium, and B vitamins',
    category: 'vegetable',
    isMedicinal: false,
    region: 'Grown worldwide',
    height: 'Edible fungus',
    lifespan: 'Fruiting body',
    uses: 'Matar mushroom, soups, stir-fries, pizzas, grilled skewers',
    nutrition: '22 kcal/100g • Selenium, Vitamin D (UV-exposed), Potassium, Vitamin B2/B3, Ergothioneine',
    benefits: 'Boosts immune defence and brain health; supports bone Vitamin D levels and thyroid selenium needs; great low-calorie meat substitute.',
    sideEffects: 'ALWAYS cook mushrooms (raw mushrooms are tough to digest and contain agaritine); NEVER forage or eat wild unknown mushrooms (many are deadly poisonous); moderate purines for gout.',
    offlineSummary: 'Button, oyster, and shiitake mushrooms are low-calorie savoury powerhouses and one of the only non-animal food sources of Vitamin D (when sun-exposed).',
    family: 'Agaricaceae',
    genus: 'Agaricus',
    order: 'Agaricales',
  ),
  TreeItem(
    title: 'Drumstick (Sahjan)',
    scientificName: 'Moringa oleifera',
    subtitle: 'Long green moringa pods rich in calcium, iron, and Vitamin C',
    category: 'vegetable',
    isMedicinal: true,
    region: 'India & South Asia',
    height: '8–12 m tree',
    lifespan: '20–40 years',
    uses: 'Sambar, drumstick curry, soups, dal',
    nutrition: '37 kcal/100g • Vitamin C (141 mg!), Calcium, Potassium, Iron, Fibre',
    benefits: 'Strengthens bones and joints; boosts immunity and blood purification; helps control blood sugar and digestion.',
    sideEffects: 'Fibrous outer skin is tough — chew out the tender inner pulp and discard tough fibres; overeating may occasionally cause mild stomach laxative effect.',
    offlineSummary: 'Drumsticks are nutrient-loaded green pods from the moringa tree, prized across Indian kitchens for bone strength and immunity.',
    family: 'Moringaceae',
    genus: 'Moringa',
    order: 'Brassicales',
  ),
  TreeItem(
    title: 'Fenugreek Leaves (Methi)',
    scientificName: 'Trigonella foenum-graecum',
    subtitle: 'Aromatic slightly bitter winter greens famous for blood sugar & iron',
    category: 'vegetable',
    isMedicinal: true,
    region: 'Mediterranean & India',
    height: '40–60 cm herb',
    lifespan: 'Annual',
    uses: 'Aloo methi, methi thepla, parathas, dal, kasuri methi',
    nutrition: '49 kcal/100g • Iron, Calcium, Vitamin K, Vitamin C, 4-Hydroxyisoleucine',
    benefits: 'Helps manage blood sugar and cholesterol; supports iron levels, digestion, and healthy lactation in new mothers.',
    sideEffects: 'Heavy medicinal amounts of fenugreek should be avoided during pregnancy; can lower blood sugar excessively when combined with diabetes drugs; may give sweat/urine a mild maple scent.',
    offlineSummary: 'Fresh methi leaves and seeds are Ayurvedic staples rich in iron, calcium, Vitamin K, and glucose-lowering soluble fibre.',
    family: 'Fabaceae',
    genus: 'Trigonella',
    order: 'Fabales',
  ),
  TreeItem(
    title: 'Coriander (Dhaniya)',
    scientificName: 'Coriandrum sativum',
    subtitle: 'Fresh citrusy culinary herb used for garnish, chutneys, and detox',
    category: 'vegetable',
    isMedicinal: true,
    region: 'Mediterranean & Western Asia',
    height: '30–50 cm herb',
    lifespan: 'Annual',
    uses: 'Green chutney, curry garnish, salads, coriander seed water',
    nutrition: '23 kcal/100g • Vitamin K, Vitamin A, Vitamin C, Potassium, Linalool',
    benefits: 'Aids smooth digestion and reduces bloating; supports kidney flush and blood sugar balance; cools body heat.',
    sideEffects: 'Rarely triggers pollen/herb allergies (itchy mouth or skin); wash thoroughly to remove soil microbes; very heavy medicinal extracts may lower blood pressure or blood sugar.',
    offlineSummary: 'Coriander leaves (cilantro) deliver refreshing flavour along with Vitamin K, Vitamin A, and antioxidants.',
    family: 'Apiaceae',
    genus: 'Coriandrum',
    order: 'Apiales',
  ),
  TreeItem(
    title: 'Mint (Pudina)',
    scientificName: 'Mentha spicata',
    subtitle: 'Cooling fragrant herb celebrated for soothing digestion and fresh breath',
    category: 'vegetable',
    isMedicinal: true,
    region: 'Europe & Asia',
    height: '30–60 cm spreading herb',
    lifespan: 'Perennial',
    uses: 'Pudina chutney, jaljeera, raita, herbal tea, lemonades',
    nutrition: '44 kcal/100g • Menthol, Vitamin A, Iron, Manganese, Rosmarinic Acid',
    benefits: 'Quickly relieves indigestion, gas, and nausea; cools the body in summer heat; clears nasal congestion and freshens breath.',
    sideEffects: 'Can relax the lower oesophageal valve and WORSEN acid reflux/GERD in some people; concentrated peppermint oil should not be given to infants.',
    offlineSummary: 'Mint leaves contain natural menthol and rosmarinic acid that relax digestive muscles and refresh the senses.',
    family: 'Lamiaceae',
    genus: 'Mentha',
    order: 'Lamiales',
  ),
  TreeItem(
    title: 'Turnip (Shalgam)',
    scientificName: 'Brassica rapa',
    subtitle: 'Mild purple-and-white winter root rich in Vitamin C and fibre',
    category: 'vegetable',
    isMedicinal: false,
    region: 'Europe & Temperate Asia',
    height: 'Bulbous root',
    lifespan: 'Biennial',
    uses: 'Shalgam sabzi, winter pickles, soups, roasted cubes',
    nutrition: '28 kcal/100g • Vitamin C, Potassium, Calcium (greens), Fibre',
    benefits: 'Supports winter immunity, healthy blood pressure, and smooth digestion; very low calorie alternative to potatoes.',
    sideEffects: 'Can cause gas/bloating in sensitive digestion; raw turnips contain mild goitrogens so cook well if managing thyroid issues.',
    offlineSummary: 'Turnips and their leafy greens are hearty low-calorie winter cruciferous vegetables packed with Vitamin C and glucosinolates.',
    family: 'Brassicaceae',
    genus: 'Brassica',
    order: 'Brassicales',
  ),
  TreeItem(
    title: 'Zucchini (Courgette)',
    scientificName: 'Cucurbita pepo',
    subtitle: 'Tender low-carb summer squash gentle on the gut and eyes',
    category: 'vegetable',
    isMedicinal: false,
    region: 'Central America & Italy',
    height: 'Bush squash',
    lifespan: 'Annual',
    uses: 'Stir-fries, grilled slices, pasta zoodles, soups',
    nutrition: '17 kcal/100g • 94% Water, Vitamin C, Vitamin B6, Potassium, Lutein',
    benefits: 'Super low-calorie and diabetic-friendly; easy on sensitive stomachs; supports eye protection and heart hydration.',
    sideEffects: 'Just like lauki, discard any zucchini that tastes unusually BITTER (toxic cucurbitacins); overeating raw peel can cause mild bloating.',
    offlineSummary: 'Zucchini is 94% water with soft digestible fibre, potassium, Vitamin B6, and eye-friendly lutein.',
    family: 'Cucurbitaceae',
    genus: 'Cucurbita',
    order: 'Cucurbitales',
  ),
  TreeItem(
    title: 'Asparagus',
    scientificName: 'Asparagus officinalis',
    subtitle: 'Delicate green spring spears rich in folate, glutathione, and prebiotics',
    category: 'vegetable',
    isMedicinal: false,
    region: 'Europe & Western Asia',
    height: 'Perennial spears',
    lifespan: '15–20 years',
    uses: 'Grilled, roasted, stir-fries, creamy soups',
    nutrition: '20 kcal/100g • Folate, Vitamin K, Vitamin C, Glutathione, Prebiotic Inulin',
    benefits: 'Supports healthy pregnancy folate levels; acts as a gentle natural diuretic to reduce water retention; protects cells with glutathione.',
    sideEffects: 'Harmlessly gives urine a distinct odour; high purines may trigger gout flare-ups if eaten in large servings; Vitamin K interacts with warfarin.',
    offlineSummary: 'Asparagus is a gourmet low-calorie vegetable treasured for folate, Vitamin K, and natural mild diuretic properties.',
    family: 'Asparagaceae',
    genus: 'Asparagus',
    order: 'Asparagales',
  ),
  TreeItem(
    title: 'Kale',
    scientificName: 'Brassica oleracea var. sabellica',
    subtitle: 'Curly dark-green leafy powerhouse loaded with Vitamins K, A, and C',
    category: 'vegetable',
    isMedicinal: false,
    region: 'Eastern Mediterranean',
    height: 'Leafy brassica',
    lifespan: 'Biennial',
    uses: 'Massaged salads, green smoothies, baked kale chips, soups',
    nutrition: '49 kcal/100g • Vitamin K (very high), Vitamin C (120 mg), Vitamin A, Calcium, Lutein',
    benefits: 'Strengthens bones, eyesight, and immunity; binds bile acids to help lower cholesterol; protects against oxidative stress.',
    sideEffects: 'Tough raw leaves can cause gas or indigestion (massage or steam lightly); high Vitamin K interferes with warfarin; eat cooked in moderation if you have hypothyroidism.',
    offlineSummary: 'Kale ranks among the highest-scoring nutrient-dense vegetables worldwide, packed with calcium, lutein, and sulforaphane.',
    family: 'Brassicaceae',
    genus: 'Brassica',
    order: 'Brassicales',
  ),
  TreeItem(
    title: 'Lettuce',
    scientificName: 'Lactuca sativa',
    subtitle: 'Crisp hydrating salad leaves low in calories and rich in Vitamin K',
    category: 'vegetable',
    isMedicinal: false,
    region: 'Ancient Egypt & Mediterranean',
    height: 'Leafy rosette',
    lifespan: 'Annual',
    uses: 'Fresh salads, wraps, sandwiches, burgers',
    nutrition: '15 kcal/100g • 95% Water, Vitamin K, Vitamin A (romaine), Folate',
    benefits: 'Adds refreshing volume to meals for weight loss; hydrates the body; dark romaine leaves support eye and bone health.',
    sideEffects: 'Because it is eaten raw, unwashed lettuce can carry bacteria (E. coli/dirt) — always rinse leaf-by-leaf in clean water; excess raw greens may bloat sensitive stomachs.',
    offlineSummary: 'Romaine and dark-leaf lettuce deliver crunchy hydration, folate, and antioxidants with almost zero calories.',
    family: 'Asteraceae',
    genus: 'Lactuca',
    order: 'Asterales',
  ),
  TreeItem(
    title: 'Celery',
    scientificName: 'Apium graveolens',
    subtitle: 'Crunchy aromatic stalks rich in electrolytes and anti-inflammatory apigenin',
    category: 'vegetable',
    isMedicinal: false,
    region: 'Mediterranean',
    height: 'Crisp stalks',
    lifespan: 'Biennial',
    uses: 'Salads, soups, stocks, green juices, dips',
    nutrition: '14 kcal/100g • 95% Water, Vitamin K, Potassium, Folate, Apigenin',
    benefits: 'Helps reduce bloating and mild water retention; supports healthy blood pressure; ultra-low-calorie crunchy snack.',
    sideEffects: 'Celery is a recognized food allergen (can cause severe reactions in sensitive individuals); high natural sodium compared to other veggies and high FODMAP mannitol can trigger IBS.',
    offlineSummary: 'Celery is 95% water with crisp fibrous stalks containing phthalides and apigenin that support vascular relaxation.',
    family: 'Apiaceae',
    genus: 'Apium',
    order: 'Apiales',
  ),
  TreeItem(
    title: 'Lotus Root (Kamal Kakdi)',
    scientificName: 'Nelumbo nucifera',
    subtitle: 'Crunchy wheel-patterned aquatic stem rich in Vitamin C and iron',
    category: 'vegetable',
    isMedicinal: false,
    region: 'India & East Asia',
    height: 'Aquatic rhizome',
    lifespan: 'Perennial',
    uses: 'Nadru yakhni, stir-fries, koftas, crispy chips',
    nutrition: '74 kcal/100g • Vitamin C (44 mg), Potassium, Copper, Iron, Dietary Fibre',
    benefits: 'Supports healthy digestion and blood pressure; boosts red blood cell formation and immunity; provides satisfying crunch.',
    sideEffects: 'ALWAYS wash inside the hollow channels thoroughly and cook well — eating raw aquatic stems risks waterborne parasites; high fibre may cause mild gas if overeaten.',
    offlineSummary: 'Kamal Kakdi is a prized Indian delicacy harvested from freshwater ponds, packed with crisp dietary fibre, potassium, and copper.',
    family: 'Nelumbonaceae',
    genus: 'Nelumbo',
    order: 'Proteales',
  ),
  TreeItem(
    title: 'Taro Root (Arbi)',
    scientificName: 'Colocasia esculenta',
    subtitle: 'Creamy starchy tropical root rich in resistant starch and potassium',
    category: 'vegetable',
    isMedicinal: false,
    region: 'South & Southeast Asia',
    height: 'Underground corm',
    lifespan: 'Perennial',
    uses: 'Sukhi arbi, dahi arbi, patra (arbi leaves), fries',
    nutrition: '112 kcal/100g • Resistant Starch, Potassium (591 mg), Vitamin E, Manganese, Fibre',
    benefits: 'Feeds beneficial gut bacteria and supports steady energy; helps manage blood pressure; gluten-free carb source.',
    sideEffects: 'NEVER eat raw arbi root or leaves — contains sharp calcium oxalate crystals that cause intense throat/mouth burning and kidney stone risk; always cook thoroughly with a splash of lemon/amchur.',
    offlineSummary: 'Arbi is a comforting Indian root vegetable packed with gut-friendly resistant starch, manganese, and Vitamin E.',
    family: 'Araceae',
    genus: 'Colocasia',
    order: 'Alismatales',
  ),
  TreeItem(
    title: 'Ridge Gourd (Turai)',
    scientificName: 'Luffa acutangula',
    subtitle: 'Soft ribbed green gourd that is light, cooling, and easy to digest',
    category: 'vegetable',
    isMedicinal: false,
    region: 'India & South Asia',
    height: 'Climbing vine',
    lifespan: 'Annual',
    uses: 'Turai sabzi, dal turai, chutney (peel), light soups',
    nutrition: '20 kcal/100g • 93% Water, Vitamin C, Vitamin A, Iron, Dietary Fibre',
    benefits: 'Soothes acidity and constipation; supports weight loss and diabetic meal plans; hydrates the body gently during illness recovery.',
    sideEffects: 'Like other gourds, taste a tiny slice before cooking — discard if unusually bitter (cucurbitacins); very mild cooling nature may not suit those preferring warming winter foods alone.',
    offlineSummary: 'Turai is an everyday Indian healing vegetable known for cooling digestion, zero heaviness, and blood-sugar-friendly fibre.',
    family: 'Cucurbitaceae',
    genus: 'Luffa',
    order: 'Cucurbitales',
  ),
  TreeItem(
    title: 'Pointed Gourd (Parwal)',
    scientificName: 'Trichosanthes dioica',
    subtitle: 'Tender green Indian gourd prized in Ayurveda for liver & gut balance',
    category: 'vegetable',
    isMedicinal: false,
    region: 'Eastern India & Bangladesh',
    height: 'Climbing vine',
    lifespan: 'Perennial',
    uses: 'Aloo parwal, stuffed bharwa parwal, parwal mithai, soups',
    nutrition: '20 kcal/100g • Vitamin C, Vitamin A, Magnesium, Potassium, Fibre',
    benefits: 'Easy to digest and supports liver health; helps regulate blood sugar and cholesterol; aids gentle weight loss.',
    sideEffects: 'Mature hard seeds inside older parwal can feel tough on sensitive digestion (scoop out hard seeds); deep-frying stuffed parwal reduces its light health benefit.',
    offlineSummary: 'Parwal is a light, nutritious summer-monsoon gourd rich in antioxidants, Vitamin C, and blood-purifying compounds.',
    family: 'Cucurbitaceae',
    genus: 'Trichosanthes',
    order: 'Cucurbitales',
  ),
  TreeItem(
    title: 'Chilli Pepper (Hari/Lal Mirch)',
    scientificName: 'Capsicum frutescens',
    subtitle: 'Fiery spice vegetable powered by metabolism-boosting capsaicin',
    category: 'vegetable',
    isMedicinal: false,
    region: 'Americas (staple across India)',
    height: '0.5–1 m plant',
    lifespan: 'Perennial',
    uses: 'Curries, tadka, chutneys, pickles, fresh accompaniment',
    nutrition: '40 kcal/100g • Capsaicin, Vitamin C (143 mg!), Vitamin A, Potassium',
    benefits: 'Boosts metabolism and endorphin mood lift; clears nasal sinuses; strong antioxidant and antibacterial properties.',
    sideEffects: 'Excess spicy chillies can trigger acid reflux, stomach burning, gastritis, or haemorrhoid irritation; always wash hands after chopping to avoid burning eyes/skin.',
    offlineSummary: 'Green and red chillies bring vibrant heat along with capsaicin, Vitamin C, and beta-carotene.',
    family: 'Solanaceae',
    genus: 'Capsicum',
    order: 'Solanales',
  ),
  TreeItem(
    title: 'Brussels Sprouts',
    scientificName: 'Brassica oleracea var. gemmifera',
    subtitle: 'Mini cabbage-like buds packed with Vitamin K, C, and alpha-lipoic acid',
    category: 'vegetable',
    isMedicinal: false,
    region: 'Belgium & Northern Europe',
    height: 'Tall stalk buds',
    lifespan: 'Biennial',
    uses: 'Roasted with olive oil, stir-fries, shaved salads',
    nutrition: '43 kcal/100g • Vitamin K, Vitamin C (85 mg), Folate, ALA Omega-3, Fibre',
    benefits: 'Supports bone strength, heart protection, and blood sugar stability; rich antioxidants help protect cells.',
    sideEffects: 'Notorious for causing gas and bloating due to sulphur compounds and raffinose; high Vitamin K interacts with blood thinners like warfarin.',
    offlineSummary: 'Brussels sprouts are miniature cruciferous powerhouses rich in fibre, Vitamin K, and plant omega-3 (ALA).',
    family: 'Brassicaceae',
    genus: 'Brassica',
    order: 'Brassicales',
  ),
];

class ScanPrediction {
  final String commonName;
  final String scientificName;
  final double confidence;
  final String source;
  final String category;
  final String? family;
  final String? genus;
  final String? order;
  final String? shortInfo;
  final String? nutrition;
  final String? benefits;
  final String? sideEffects;
  final String? assetImage;
  final String? localImagePath;

  const ScanPrediction({
    required this.commonName,
    required this.scientificName,
    required this.confidence,
    required this.source,
    this.category = 'tree',
    this.family,
    this.genus,
    this.order,
    this.shortInfo,
    this.nutrition,
    this.benefits,
    this.sideEffects,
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
        category: offlineMatch?.category ?? 'tree',
        family: offlineMatch?.family,
        genus: offlineMatch?.genus,
        order: offlineMatch?.order,
        shortInfo:
            offlineMatch?.subtitle ?? 'Identified on-device without internet',
        nutrition: offlineMatch?.nutrition,
        benefits: offlineMatch?.benefits,
        sideEffects: offlineMatch?.sideEffects,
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


// ============================================================================
// BOTANA v4.0.0 SMART ENGINES (100% OFFLINE-FIRST + ZERO EXTRA PACKAGES)
// ============================================================================

class PlantCareInfo {
  final String sunlight;
  final String watering;
  final String soil;
  final String safetyLevel; // 'Safe', 'Moderate / Seeds Unsafe', 'Caution / Toxic'
  final String safetyNote;

  const PlantCareInfo({
    required this.sunlight,
    required this.watering,
    required this.soil,
    required this.safetyLevel,
    required this.safetyNote,
  });
}

class BotanaCareHelper {
  static PlantCareInfo getCareAndSafety(TreeItem item) {
    final text =
        '${item.title} ${item.scientificName} ${item.sideEffects ?? ''} ${item.uses ?? ''}'
            .toLowerCase();

    // Pet & Child Safety classification
    String safetyLevel = 'Generally Safe';
    String safetyNote =
        'Safe for everyday culinary/garden contact when washed properly.';

    if (text.contains('toxic to dogs') ||
        text.contains('toxic if swallowed') ||
        text.contains('deadly poisonous') ||
        text.contains('cyanide') ||
        text.contains('solanine') ||
        text.contains('cucurbitacin') ||
        text.contains('caramboxin') ||
        text.contains('hypoglycin')) {
      safetyLevel = 'Caution Required';
      if (text.contains('toxic to dogs') || text.contains('toxic to')) {
        safetyNote =
            'Keep away from pets (dogs/cats) and follow preparation cautions.';
      } else if (text.contains('cyanide') || text.contains('seeds')) {
        safetyNote =
            'Flesh is safe, but avoid chewing pits/seeds or unripe toxic parts.';
      } else {
        safetyNote =
            'Follow food safety precautions listed above before consuming.';
      }
    } else if (text.contains('latex') ||
        text.contains('pregnancy') ||
        text.contains('sap') ||
        text.contains('oxalate') ||
        text.contains('warfarin') ||
        text.contains('allergy') ||
        text.contains('kidney')) {
      safetyLevel = 'Moderate / Caution';
      safetyNote =
          'Safe in normal portions; check allergy, pregnancy, or kidney cautions above.';
    }

    // Growing & Care Guide
    if (item.category == 'vegetable') {
      final isLeafy = text.contains('spinach') ||
          text.contains('palak') ||
          text.contains('lettuce') ||
          text.contains('coriander') ||
          text.contains('mint') ||
          text.contains('methi') ||
          text.contains('kale');
      return PlantCareInfo(
        sunlight: isLeafy
            ? '4–5 hours morning sun / bright indirect light'
            : '6–8 hours direct sunlight daily',
        watering: isLeafy
            ? 'Keep topsoil lightly moist every 1–2 days'
            : 'Deep watering every 2–3 days; avoid waterlogging',
        soil: 'Loose, compost-rich well-draining garden soil (pH 6.0–7.0)',
        safetyLevel: safetyLevel,
        safetyNote: safetyNote,
      );
    }

    if (item.category == 'fruit') {
      final isVine = text.contains('vine') ||
          text.contains('melon') ||
          text.contains('grape') ||
          text.contains('passion');
      return PlantCareInfo(
        sunlight: '6+ hours full sunlight for sweet fruit production',
        watering: isVine
            ? 'Regular moisture at root base every 2 days during fruiting'
            : 'Deep root watering twice a week; mulch soil in Indian summers',
        soil: 'Fertile loamy soil with vermicompost & good drainage',
        safetyLevel: safetyLevel,
        safetyNote: safetyNote,
      );
    }

    // Tree default
    final isHardy = text.contains('neem') ||
        text.contains('banyan') ||
        text.contains('peepal') ||
        text.contains('baobab') ||
        text.contains('moringa') ||
        text.contains('tamarind');
    return PlantCareInfo(
      sunlight: 'Full open sunlight (6+ hours daily)',
      watering: isHardy
          ? 'Young saplings: 2–3x/week; mature trees are drought-tolerant'
          : 'Weekly deep watering for first 2 years; moderate once established',
      soil: 'Deep well-draining native soil enriched with organic compost',
      safetyLevel: safetyLevel,
      safetyNote: safetyNote,
    );
  }

  static String buildWhatsAppShareText(TreeItem item) {
    final benefits = OfflineTreeDatabase.defaultBenefitsFor(item);
    final sideEffects = OfflineTreeDatabase.defaultSideEffectsFor(item);
    final care = getCareAndSafety(item);
    final buf = StringBuffer();
    buf.writeln('🌿 *${item.title}* (${item.scientificName})');
    if (item.nutrition != null && item.nutrition!.isNotEmpty) {
      buf.writeln('🧪 *Nutrients:* ${item.nutrition}');
    }
    buf.writeln('');
    buf.writeln('✅ *Fayde (Benefits):* $benefits');
    buf.writeln('');
    buf.writeln('⚠️ *Nuksan / Savdhani:* $sideEffects');
    buf.writeln('');
    buf.writeln('🛡️ *Safety:* ${care.safetyLevel} — ${care.safetyNote}');
    buf.writeln('— Shared via *Botana App*');
    return buf.toString();
  }
}

class HealthGoal {
  final String id;
  final String title;
  final String subtitle;
  final List<String> positiveKeywords;
  final List<String> cautionKeywords;

  const HealthGoal({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.positiveKeywords,
    required this.cautionKeywords,
  });
}

class HealthGoalEngine {
  static const List<HealthGoal> goals = [
    HealthGoal(
      id: 'diabetes',
      title: 'Diabetes-Friendly',
      subtitle: 'Low-GI & blood-sugar supporting foods',
      positiveKeywords: [
        'blood sugar',
        'low glycaemic',
        'insulin',
        'diabetic-friendly',
        'charantin',
        'jamboline',
        'methi',
        'karela',
        'jamun',
        'guava',
        'amla',
      ],
      cautionKeywords: [
        'spike blood sugar',
        'high natural sugar',
        'high glycaemic',
        'hypoglycaemia',
        'raise blood sugar',
      ],
    ),
    HealthGoal(
      id: 'weight_loss',
      title: 'Weight Loss',
      subtitle: 'Low-calorie, high-fibre & hydrating picks',
      positiveKeywords: [
        'weight loss',
        'weight control',
        'weight management',
        'low calorie',
        'low-calorie',
        '92% water',
        '95% water',
        'low-carb',
        'keeps you full',
      ],
      cautionKeywords: [
        'calorie-dense',
        'weight gain',
        'high in calories',
        'deep-fried',
      ],
    ),
    HealthGoal(
      id: 'immunity',
      title: 'Immunity Boost',
      subtitle: 'Vitamin C, antioxidants & herbal defence',
      positiveKeywords: [
        'immunity',
        'immune',
        'vitamin c',
        'allicin',
        'gingerol',
        'antibacterial',
        'antioxidant',
      ],
      cautionKeywords: ['allergen', 'toxic if swallowed'],
    ),
    HealthGoal(
      id: 'iron',
      title: 'Haemoglobin & Iron',
      subtitle: 'Fights fatigue & supports healthy blood',
      positiveKeywords: [
        'haemoglobin',
        'anaemia',
        'iron',
        'folate',
        'red blood cell',
        'blood circulation',
      ],
      cautionKeywords: ['oxalates', 'blood-thinning'],
    ),
    HealthGoal(
      id: 'digestion',
      title: 'Digestion & Gut',
      subtitle: 'Relieves constipation, acidity & bloating',
      positiveKeywords: [
        'constipation',
        'digestion',
        'papain',
        'gut',
        'prebiotic',
        'acidity relief',
        'bloating',
        'nausea',
      ],
      cautionKeywords: [
        'acid reflux',
        'heartburn',
        'fodmap',
        'trigger gas',
        'gerd',
        'heavy to digest',
      ],
    ),
    HealthGoal(
      id: 'heart',
      title: 'Heart & BP Health',
      subtitle: 'Cholesterol balance & healthy blood pressure',
      positiveKeywords: [
        'heart health',
        'blood pressure',
        'cholesterol',
        'ldl',
        'nitrates',
        'oleic acid',
        'lycopene',
        'potassium',
      ],
      cautionKeywords: [
        'saturated fat',
        'high in sodium',
        'statins',
        'blood pressure medications',
      ],
    ),
    HealthGoal(
      id: 'kidney_caution',
      title: 'Kidney-Stone Care',
      subtitle: 'Hydrating choices & high-oxalate cautions',
      positiveKeywords: [
        'prevent calcium kidney stones',
        'citrate',
        'hydrating',
        '95% water',
        'kidney flush',
        '92% water',
      ],
      cautionKeywords: [
        'kidney stone',
        'oxalate',
        'kidney disease',
        'high potassium',
        'starfruit',
      ],
    ),
    HealthGoal(
      id: 'skin_eye',
      title: 'Skin, Hair & Eyes',
      subtitle: 'Beta-carotene, lutein, collagen & glow',
      positiveKeywords: [
        'eyesight',
        'vision',
        'lutein',
        'beta-carotene',
        'skin',
        'hair',
        'collagen',
      ],
      cautionKeywords: ['contact dermatitis', 'skin rash', 'skin irritation'],
    ),
  ];

  static List<TreeItem> getBestItems(HealthGoal goal) {
    final scored = <MapEntry<TreeItem, int>>[];
    for (final item in OfflineTreeDatabase.curatedItems) {
      final hay =
          '${item.title} ${item.subtitle} ${item.nutrition ?? ''} ${item.benefits ?? ''} ${item.uses ?? ''}'
              .toLowerCase();
      int score = 0;
      for (final kw in goal.positiveKeywords) {
        if (hay.contains(kw)) score++;
      }
      if (score > 0) {
        scored.add(MapEntry(item, score));
      }
    }
    scored.sort((a, b) => b.value.compareTo(a.value));
    return scored.take(15).map((e) => e.key).toList();
  }

  static List<TreeItem> getCautionItems(HealthGoal goal) {
    final matches = <TreeItem>[];
    for (final item in OfflineTreeDatabase.curatedItems) {
      final side = (item.sideEffects ?? '').toLowerCase();
      if (side.isEmpty) continue;
      for (final kw in goal.cautionKeywords) {
        if (side.contains(kw)) {
          matches.add(item);
          break;
        }
      }
    }
    return matches.take(12).toList();
  }
}

class SeasonalGuideEngine {
  static String currentIndianSeason() {
    final m = DateTime.now().month;
    if (m >= 3 && m <= 6) return 'summer';
    if (m >= 7 && m <= 10) return 'monsoon';
    return 'winter';
  }

  static const Map<String, List<String>> _seasonTitles = {
    'summer': [
      'Mango (Fruit)',
      'Watermelon (Tarbooz)',
      'Muskmelon (Kharbuja)',
      'Lychee (Litchi)',
      'Bael (Wood Apple)',
      'Jackfruit (Kathal)',
      'Peach (Aadoo)',
      'Plum (Aloobukhara)',
      'Cherry',
      'Apricot (Khubani)',
      'Cucumber (Kheera)',
      'Bottle Gourd (Lauki / Ghiyas)',
      'Ridge Gourd (Turai)',
      'Pointed Gourd (Parwal)',
      'Bitter Gourd (Karela)',
      'Okra (Bhindi / Ladyfinger)',
      'Mint (Pudina)',
      'Drumstick (Sahjan)',
      'Zucchini (Courgette)',
      'Coconut Palm',
    ],
    'monsoon': [
      'Jamun (Black Plum)',
      'Pear (Nashpati)',
      'Pomegranate (Anar)',
      'Plum (Aloobukhara)',
      'Peach (Aadoo)',
      'Dragon Fruit (Kamalam)',
      'Apple',
      'Guava (Amrood)',
      'Bitter Gourd (Karela)',
      'Bottle Gourd (Lauki / Ghiyas)',
      'Ridge Gourd (Turai)',
      'Pointed Gourd (Parwal)',
      'Sweet Corn (Bhutta / Makka)',
      'Taro Root (Arbi)',
      'Okra (Bhindi / Ladyfinger)',
      'Ginger (Adrak)',
      'Garlic (Lahsun)',
      'Lotus Root (Kamal Kakdi)',
      'Neem',
    ],
    'winter': [
      'Amla (Indian Gooseberry)',
      'Orange',
      'Guava (Amrood)',
      'Strawberry',
      'Grapes',
      'Apple',
      'Custard Apple (Sitaphal)',
      'Sapota (Chikoo)',
      'Persimmon (Japani Phal)',
      'Dates (Khajoor)',
      'Kiwi',
      'Spinach (Palak)',
      'Carrot (Gajar)',
      'Radish (Mooli)',
      'Cauliflower (Phool Gobhi)',
      'Cabbage (Patta Gobhi)',
      'Broccoli',
      'Green Peas (Matar)',
      'Fenugreek Leaves (Methi)',
      'Beetroot (Chukandar)',
      'Sweet Potato (Shakarkandi)',
      'Turnip (Shalgam)',
      'Coriander (Dhaniya)',
      'Kale',
    ],
    'all': [
      'Banana',
      'Papaya',
      'Lemon (Nimbu)',
      'Pineapple (Ananas)',
      'Avocado',
      'Fig (Anjeer)',
      'Tomato (Tamatar)',
      'Potato (Aloo)',
      'Onion (Pyaz)',
      'Eggplant (Brinjal / Baingan)',
      'Pumpkin (Kaddu)',
      'Bell Pepper (Shimla Mirch)',
      'Green Beans (French Beans)',
      'Mushroom',
      'Chilli Pepper (Hari/Lal Mirch)',
      'Moringa (Drumstick Tree)',
    ],
  };

  static String seasonTip(String season) {
    switch (season) {
      case 'summer':
        return 'Summer (Mar–Jun): Focus on 90%+ water melons, lauki, cucumber, bael sharbat, and pudina to beat Indian heat & prevent dehydration.';
      case 'monsoon':
        return 'Monsoon (Jul–Oct): Wash produce thoroughly, cook leafy greens well, and add immunity boosters like ginger, garlic, jamun, and karela.';
      case 'winter':
        return 'Winter (Nov–Feb): Peak season for fresh leafy greens (palak, methi), red carrots, amla, oranges, peas, and sweet potato for warmth & immunity.';
      default:
        return 'Year-Round Staples: Reliable everyday fruits, vegetables, and kitchen herbs available fresh across all Indian seasons.';
    }
  }

  static List<TreeItem> getItemsForSeason(String season) {
    final names = _seasonTitles[season] ?? _seasonTitles['all']!;
    final out = <TreeItem>[];
    for (final name in names) {
      final item = OfflineTreeDatabase.findExact(name);
      if (item != null) out.add(item);
    }
    return out;
  }
}

class GardenPlant {
  final String id;
  final String name;
  final String species;
  final int waterEveryDays;
  final int fertilizeEveryDays;
  final String lastWateredIso;
  final String lastFertilizedIso;
  final String notes;

  const GardenPlant({
    required this.id,
    required this.name,
    required this.species,
    required this.waterEveryDays,
    required this.fertilizeEveryDays,
    required this.lastWateredIso,
    required this.lastFertilizedIso,
    this.notes = '',
  });

  int get daysUntilWater {
    final last = DateTime.tryParse(lastWateredIso) ?? DateTime.now();
    final nextDue = last.add(Duration(days: waterEveryDays));
    final today = DateTime.now();
    final d1 = DateTime(today.year, today.month, today.day);
    final d2 = DateTime(nextDue.year, nextDue.month, nextDue.day);
    return d2.difference(d1).inDays;
  }

  int get daysUntilFertilize {
    final last = DateTime.tryParse(lastFertilizedIso) ?? DateTime.now();
    final nextDue = last.add(Duration(days: fertilizeEveryDays));
    final today = DateTime.now();
    final d1 = DateTime(today.year, today.month, today.day);
    final d2 = DateTime(nextDue.year, nextDue.month, nextDue.day);
    return d2.difference(d1).inDays;
  }

  GardenPlant copyWith({
    String? lastWateredIso,
    String? lastFertilizedIso,
    int? waterEveryDays,
    int? fertilizeEveryDays,
    String? notes,
  }) =>
      GardenPlant(
        id: id,
        name: name,
        species: species,
        waterEveryDays: waterEveryDays ?? this.waterEveryDays,
        fertilizeEveryDays: fertilizeEveryDays ?? this.fertilizeEveryDays,
        lastWateredIso: lastWateredIso ?? this.lastWateredIso,
        lastFertilizedIso: lastFertilizedIso ?? this.lastFertilizedIso,
        notes: notes ?? this.notes,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'species': species,
        'waterEveryDays': waterEveryDays,
        'fertilizeEveryDays': fertilizeEveryDays,
        'lastWateredIso': lastWateredIso,
        'lastFertilizedIso': lastFertilizedIso,
        'notes': notes,
      };

  factory GardenPlant.fromJson(Map<String, dynamic> m) => GardenPlant(
        id: m['id']?.toString() ?? '',
        name: m['name']?.toString() ?? 'My Plant',
        species: m['species']?.toString() ?? '',
        waterEveryDays: asInt(m['waterEveryDays'], 2).clamp(1, 60),
        fertilizeEveryDays: asInt(m['fertilizeEveryDays'], 21).clamp(7, 90),
        lastWateredIso:
            m['lastWateredIso']?.toString() ?? DateTime.now().toIso8601String(),
        lastFertilizedIso: m['lastFertilizedIso']?.toString() ??
            DateTime.now().toIso8601String(),
        notes: m['notes']?.toString() ?? '',
      );
}

class MyGardenStorage {
  static const String _key = 'botana_my_garden_v1';

  static Future<List<GardenPlant>> getPlants() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(_key) ?? [];
      final out = <GardenPlant>[];
      for (final s in raw) {
        try {
          final decoded = json.decode(s);
          if (decoded is Map<String, dynamic>) {
            out.add(GardenPlant.fromJson(decoded));
          }
        } catch (_) {}
      }
      out.sort((a, b) => a.daysUntilWater.compareTo(b.daysUntilWater));
      return out;
    } catch (_) {
      return [];
    }
  }

  static Future<void> savePlants(List<GardenPlant> list) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _key,
        list.map((e) => json.encode(e.toJson())).toList(),
      );
    } catch (_) {}
  }

  static Future<void> addPlant(GardenPlant plant) async {
    final list = await getPlants();
    list.insert(0, plant);
    await savePlants(list);
  }

  static Future<void> markWatered(String id) async {
    final list = await getPlants();
    final nowIso = DateTime.now().toIso8601String();
    final updated = list
        .map((p) => p.id == id ? p.copyWith(lastWateredIso: nowIso) : p)
        .toList();
    await savePlants(updated);
  }

  static Future<void> markFertilized(String id) async {
    final list = await getPlants();
    final nowIso = DateTime.now().toIso8601String();
    final updated = list
        .map((p) => p.id == id ? p.copyWith(lastFertilizedIso: nowIso) : p)
        .toList();
    await savePlants(updated);
  }

  static Future<void> removePlant(String id) async {
    final list = await getPlants();
    list.removeWhere((p) => p.id == id);
    await savePlants(list);
  }
}

class QuizQuestion {
  final String prompt;
  final List<String> options;
  final int correctIndex;
  final String explanation;

  const QuizQuestion({
    required this.prompt,
    required this.options,
    required this.correctIndex,
    required this.explanation,
  });
}

class DailyQuizEngine {
  static const String _streakKey = 'botana_quiz_streak_v1';
  static const String _bestKey = 'botana_quiz_best_v1';
  static const String _lastDayKey = 'botana_quiz_last_day_v1';

  static Future<Map<String, int>> loadStats() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return {
        'streak': prefs.getInt(_streakKey) ?? 0,
        'best': prefs.getInt(_bestKey) ?? 0,
      };
    } catch (_) {
      return {'streak': 0, 'best': 0};
    }
  }

  static Future<Map<String, int>> recordResult(int score) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.now();
      final todayStr = '${now.year}-${now.month}-${now.day}';
      final yesterday = now.subtract(const Duration(days: 1));
      final yesterdayStr =
          '${yesterday.year}-${yesterday.month}-${yesterday.day}';

      int streak = prefs.getInt(_streakKey) ?? 0;
      final lastDay = prefs.getString(_lastDayKey) ?? '';
      if (lastDay == yesterdayStr) {
        streak += 1;
      } else if (lastDay != todayStr) {
        streak = 1;
      }

      int best = prefs.getInt(_bestKey) ?? 0;
      if (score > best) best = score;

      await prefs.setInt(_streakKey, streak);
      await prefs.setInt(_bestKey, best);
      await prefs.setString(_lastDayKey, todayStr);
      return {'streak': streak, 'best': best};
    } catch (_) {
      return {'streak': 1, 'best': score};
    }
  }

  static List<QuizQuestion> generateQuestions({int seedOffset = 0}) {
    final items = OfflineTreeDatabase.curatedItems
        .where((i) =>
            i.benefits != null &&
            i.sideEffects != null &&
            i.scientificName.isNotEmpty)
        .toList();
    if (items.length < 6) return [];

    final now = DateTime.now();
    final rng = math.Random(
      now.year * 10000 + now.month * 100 + now.day + seedOffset * 97,
    );
    final pool = List<TreeItem>.from(items)..shuffle(rng);
    final questions = <QuizQuestion>[];

    for (int qIdx = 0; qIdx < 5 && qIdx < pool.length; qIdx++) {
      final target = pool[qIdx];
      final distractors = items
          .where((e) => e.title != target.title)
          .toList()
        ..shuffle(rng);
      final choices = <TreeItem>[target, ...distractors.take(3)]..shuffle(rng);
      final correctIdx = choices.indexWhere((e) => e.title == target.title);

      final kind = qIdx % 4;
      if (kind == 0) {
        final shortBen = target.benefits!.split(';').first.trim();
        questions.add(QuizQuestion(
          prompt: 'Which plant/food is especially known for: "$shortBen"?',
          options: choices.map((c) => c.title).toList(),
          correctIndex: correctIdx,
          explanation: '${target.title} (${target.scientificName}): $shortBen.',
        ));
      } else if (kind == 1) {
        final shortSide = target.sideEffects!.split(';').first.trim();
        questions.add(QuizQuestion(
          prompt: 'Which item carries this safety caution: "$shortSide"?',
          options: choices.map((c) => c.title).toList(),
          correctIndex: correctIdx,
          explanation: 'Caution for ${target.title}: $shortSide.',
        ));
      } else if (kind == 2) {
        questions.add(QuizQuestion(
          prompt:
              'What is the common name for the species "${target.scientificName}"?',
          options: choices.map((c) => c.title).toList(),
          correctIndex: correctIdx,
          explanation:
              '${target.scientificName} is ${target.title} (Family: ${target.family ?? 'Plantae'}).',
        ));
      } else {
        final nut = target.nutrition ?? target.subtitle;
        questions.add(QuizQuestion(
          prompt: 'Which entry matches these key nutrients/traits: "$nut"?',
          options: choices.map((c) => c.title).toList(),
          correctIndex: correctIdx,
          explanation: '${target.title} — $nut.',
        ));
      }
    }
    return questions;
  }
}

class BotanaQaEngine {
  /// Generates an instant offline-first answer from the curated database
  /// (and enriches via Cloudflare Worker if available online).
  static String buildOfflineAnswer(String question, {TreeItem? contextItem}) {
    final q = question.trim().toLowerCase();
    if (q.isEmpty) {
      return 'Please type a question about any tree, fruit, vegetable, health goal, or plant care.';
    }

    TreeItem? item = contextItem;
    if (item == null) {
      for (final candidate in OfflineTreeDatabase.curatedItems) {
        final t = candidate.title.toLowerCase();
        final firstWord = t.split(' ').first.replaceAll(RegExp(r'[^a-z]'), '');
        if (q.contains(t) ||
            (firstWord.length >= 4 && q.contains(firstWord)) ||
            q.contains(candidate.scientificName.toLowerCase())) {
          item = candidate;
          break;
        }
      }
    }

    if (item != null) {
      final care = BotanaCareHelper.getCareAndSafety(item);
      final benefits = OfflineTreeDatabase.defaultBenefitsFor(item);
      final sideEffects = OfflineTreeDatabase.defaultSideEffectsFor(item);

      if (q.contains('nuksan') ||
          q.contains('side') ||
          q.contains('harm') ||
          q.contains('safe') ||
          q.contains('preg') ||
          q.contains('kidney') ||
          q.contains('pet') ||
          q.contains('dog') ||
          q.contains('caution')) {
        return '⚠️ ${item.title} — Precautions & Side Effects:\n$sideEffects\n\n🛡️ Safety Badge: ${care.safetyLevel} (${care.safetyNote})';
      }

      if (q.contains('diabet') || q.contains('sugar') || q.contains('bp')) {
        return '🩺 ${item.title} for Blood Sugar / BP:\n• Benefits: $benefits\n• Watch out: $sideEffects\n\nTip: Always check portion size and consult a doctor if taking daily medication.';
      }

      if (q.contains('care') ||
          q.contains('grow') ||
          q.contains('water') ||
          q.contains('sun') ||
          q.contains('soil') ||
          q.contains('pani') ||
          q.contains('dhoop')) {
        return '🌱 Growing & Care Guide for ${item.title}:\n• Sunlight: ${care.sunlight}\n• Watering: ${care.watering}\n• Soil: ${care.soil}';
      }

      if (q.contains('nutri') || q.contains('vitamin') || q.contains('calor')) {
        return '🧪 ${item.title} Key Nutrients:\n${item.nutrition ?? 'Rich in natural plant vitamins, fibre, and antioxidants.'}\n\n✅ Top Benefits: $benefits';
      }

      return '🌿 ${item.title} (${item.scientificName}):\n• Nutrients: ${item.nutrition ?? 'Natural botanical compounds'}\n• Benefits (Fayde): $benefits\n• Side Effects (Nuksan): $sideEffects';
    }

    // General health-goal question fallback
    if (q.contains('diabet') || q.contains('sugar')) {
      return '🩺 Top Diabetes-Friendly offline picks: Bitter Gourd (Karela), Jamun, Guava, Amla, Methi (Fenugreek), Spinach, and Broccoli.\n⚠️ Limit large portions of very sweet ripe Mango, Banana, Dates, and Chikoo.';
    }
    if (q.contains('weight') || q.contains('motapa') || q.contains('fat')) {
      return '⚖️ Top Weight-Loss picks: Bottle Gourd (Lauki), Cucumber, Watermelon, Papaya, Spinach, Broccoli, and Ridge Gourd (Turai) — all under 45 kcal/100g.';
    }
    if (q.contains('iron') || q.contains('blood') || q.contains('haemoglobin')) {
      return '🩸 Iron & Blood-Support picks: Spinach (Palak), Pomegranate (Anar), Beetroot, Dates (Khajoor), Moringa/Drumstick, and Mulberry. Pair with Lemon or Amla (Vitamin C) for better iron absorption!';
    }
    if (q.contains('leaf') ||
        q.contains('yellow') ||
        q.contains('spot') ||
        q.contains('insect') ||
        q.contains('keeda') ||
        q.contains('patti')) {
      return '🩺 Quick Plant Care Tip:\n• Yellow leaves: Check for overwatering/drainage and add vermicompost.\n• Brown spots / pests: Prune affected leaves and spray diluted Neem oil (5 ml neem oil + 2 ml mild soap in 1 L water) in the evening.\n• Use the Plant Doctor camera scanner for a visual check!';
    }

    return 'I checked Botana’s offline knowledge base for "$question". Try mentioning a specific tree, fruit, or vegetable name (like Neem, Mango, Karela, Lauki, Spinach, Avocado) or open Health Goal Finder in the Tools tab!';
  }
}
