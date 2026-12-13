import 'dart:convert';
import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'tree_core.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Future.wait([
    AppStrings.loadSavedLanguage(),
    AppSettings.loadTheme(),
  ]);
  runApp(const BotanaApp());
}

class BotanaApp extends StatelessWidget {
  const BotanaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: AppSettings.themeNotifier,
      builder: (context, themeMode, _) {
        return ValueListenableBuilder<String>(
          valueListenable: AppStrings.langNotifier,
          builder: (context, langCode, _) {
            final lang = AppStrings.current;
            return MaterialApp(
              title: AppStrings.t('app_title'),
              debugShowCheckedModeBanner: false,
              themeMode: themeMode,
              theme: ThemeData(
                colorScheme: ColorScheme.fromSeed(
                  seedColor: const Color(0xFF1B5E20),
                  brightness: Brightness.light,
                ),
                useMaterial3: true,
                scaffoldBackgroundColor: const Color(0xFFF4F7F3),
                appBarTheme: const AppBarTheme(
                  backgroundColor: Color(0xFF1B5E20),
                  foregroundColor: Colors.white,
                  elevation: 0,
                ),
              ),
              darkTheme: ThemeData(
                colorScheme: ColorScheme.fromSeed(
                  seedColor: const Color(0xFF4CAF50),
                  brightness: Brightness.dark,
                ),
                useMaterial3: true,
                scaffoldBackgroundColor: const Color(0xFF0F1510),
                appBarTheme: const AppBarTheme(
                  backgroundColor: Color(0xFF162519),
                  foregroundColor: Colors.white,
                  elevation: 0,
                ),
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
          BotanaToolsHubScreen(),
          ScanHistoryScreen(),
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
            icon: const Icon(Icons.eco_outlined),
            selectedIcon: const Icon(Icons.eco),
            label: AppStrings.t('explore'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.grid_view_outlined),
            selectedIcon: const Icon(Icons.grid_view),
            label: AppStrings.t('tools'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.history_outlined),
            selectedIcon: const Icon(Icons.history),
            label: AppStrings.t('history'),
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
  List<TreeItem> _items = [];
  bool _isLoading = true;
  int _searchMode = 0; // 0 = Offline DB, 1 = Online Wiki, 2 = GBIF
  String _categoryFilter = 'all'; // all, tree, fruit, vegetable, medicinal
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
    final requestedCategory = _categoryFilter;
    final featured = OfflineTreeDatabase.getFeatured(
      categoryFilter: requestedCategory,
      limit: 60,
    );
    setState(() {
      _showingFeatured = true;
      _items = featured;
      _isLoading = false;
      _isOfflineBanner = false;
    });

    try {
      final top = featured.take(18).toList();
      if (top.isEmpty) return;
      final titles = top.map((t) => t.scientificName).toSet().join('|');
      final url = Uri.https('en.wikipedia.org', '/w/api.php', {
        'action': 'query',
        'format': 'json',
        'redirects': '1',
        'prop': 'pageimages',
        'piprop': 'thumbnail',
        'pithumbsize': '320',
        'titles': titles,
      });
      final response =
          await http.get(url, headers: kWikiHeaders).timeout(kApiTimeout);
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

      if (!mounted || !_showingFeatured || _categoryFilter != requestedCategory) return;
      setState(() {
        _items = featured.map((item) {
          final key = item.scientificName.toLowerCase();
          final target = redirectMap[key] ?? key;
          final thumb = titleToThumb[target] ?? titleToThumb[key];
          if (thumb == null) return item;
          return item.copyWith(imageUrl: thumb);
        }).toList();
      });
    } catch (_) {}
  }

  Future<void> _searchItems(String rawQuery) async {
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
      await _searchWikipedia(query);
    } else {
      await _searchGbifPlants(query);
    }
  }

  Future<void> _searchOfflineDatabase(String query) async {
    await OfflineTreeDatabase.ensureLoaded();
    final matches = OfflineTreeDatabase.search(
      query,
      categoryFilter: _categoryFilter,
      limit: 80,
    );
    if (!mounted) return;
    setState(() {
      _items = matches;
      _isLoading = false;
    });
  }

  Future<void> _searchWikipedia(String query) async {
    final langCode = AppStrings.code;
    try {
      final results = await _queryWikiSearch(langCode, query);
      if (results.isNotEmpty) {
        if (!mounted) return;
        setState(() {
          _items = results;
          _isLoading = false;
        });
        return;
      }
      if (langCode != 'en') {
        final enResults = await _queryWikiSearch('en', query);
        if (enResults.isNotEmpty && mounted) {
          setState(() {
            _items = enResults;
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
    final suffix = _categoryFilter == 'fruit'
        ? ' fruit'
        : _categoryFilter == 'vegetable'
            ? ' vegetable'
            : _categoryFilter == 'tree'
                ? ' tree'
                : ' plant';
    final searchTerm =
        (langCode == 'en' && !query.contains(' ')) ? '$query$suffix' : query;
    final url = Uri.https('$langCode.wikipedia.org', '/w/api.php', {
      'action': 'query',
      'format': 'json',
      'generator': 'search',
      'gsrsearch': searchTerm,
      'gsrnamespace': '0',
      'gsrlimit': '20',
      'prop': 'pageimages|extracts|description|pageprops',
      'piprop': 'thumbnail',
      'pithumbsize': '320',
      'exintro': '1',
      'explaintext': '1',
      'exchars': '200',
      'exlimit': '20',
    });
    final response =
        await http.get(url, headers: kWikiHeaders).timeout(kApiTimeout);
    if (response.statusCode != 200) return [];

    final data = json.decode(response.body);
    final pagesMap = data['query']?['pages'];
    if (pagesMap is! Map || pagesMap.isEmpty) return [];

    final pagesList = pagesMap.values.whereType<Map>().toList()
      ..sort((a, b) =>
          asInt(a['index'], 9999).compareTo(asInt(b['index'], 9999)));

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
              : 'Botanical encyclopedia entry';
      final thumb = p['thumbnail']?['source']?.toString();
      final offlineRec = OfflineTreeDatabase.findExact(title);

      results.add(TreeItem(
        title: title,
        scientificName: offlineRec?.scientificName ?? title,
        subtitle: subtitle,
        category: offlineRec?.category ??
            (_categoryFilter == 'fruit' || _categoryFilter == 'vegetable'
                ? _categoryFilter
                : 'tree'),
        isMedicinal: offlineRec?.isMedicinal ?? false,
        nutrition: offlineRec?.nutrition,
        benefits: offlineRec?.benefits,
        sideEffects: offlineRec?.sideEffects,
        imageUrl: thumb,
        assetImage: offlineRec?.assetImage ??
            OfflineTreeDatabase.findAssetImage(title),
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
      final url = Uri.https('api.gbif.org', '/v1/species/search', {
        'q': query,
        'higherTaxonKey': '6',
        'datasetKey': kGbifBackboneKey,
        'rank': 'SPECIES',
        'status': 'ACCEPTED',
        'limit': '30',
      });
      final response = await http.get(url).timeout(kApiTimeout);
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
            category: offlineRec?.category ?? 'tree',
            isMedicinal: offlineRec?.isMedicinal ?? false,
            nutrition: offlineRec?.nutrition,
            benefits: offlineRec?.benefits,
            sideEffects: offlineRec?.sideEffects,
            offlineSummary: offlineRec?.offlineSummary,
            assetImage: offlineRec?.assetImage ??
                OfflineTreeDatabase.findAssetImage(canonical),
            family: family ?? offlineRec?.family,
            genus: genus ?? offlineRec?.genus,
            order: order ?? offlineRec?.order,
          ));
        }

        setState(() {
          _items = results;
          _isLoading = false;
        });
      } else {
        await _fallbackOfflineSearch(query);
      }
    } catch (_) {
      await _fallbackOfflineSearch(query);
    }
  }

  List<String> _quickChipsForCategory() {
    switch (_categoryFilter) {
      case 'fruit':
        return const [
          'Mango',
          'Apple',
          'Banana',
          'Pomegranate',
          'Papaya',
          'Avocado',
          'Guava',
          'Kiwi',
          'Dragon Fruit',
          'Dates',
        ];
      case 'vegetable':
        return const [
          'Spinach',
          'Bitter Gourd',
          'Bottle Gourd',
          'Broccoli',
          'Garlic',
          'Ginger',
          'Beetroot',
          'Okra',
          'Carrot',
          'Tomato',
        ];
      case 'medicinal':
        return const [
          'Neem',
          'Amla',
          'Moringa',
          'Bael',
          'Ginger',
          'Garlic',
          'Bitter Gourd',
          'Peepal',
          'Sandalwood',
        ];
      case 'tree':
        return const [
          'Neem',
          'Banyan',
          'Peepal',
          'Teak',
          'Oak',
          'Baobab',
          'Deodar',
          'Maple',
          'Eucalyptus',
        ];
      default:
        return const [
          'Neem',
          'Mango',
          'Spinach',
          'Apple',
          'Bitter Gourd',
          'Amla',
          'Avocado',
          'Ginger',
          'Banyan',
          'Broccoli',
        ];
    }
  }

  void _selectCategory(String cat) {
    if (_categoryFilter == cat) return;
    setState(() => _categoryFilter = cat);
    if (_searchController.text.trim().isNotEmpty) {
      _searchItems(_searchController.text);
    } else {
      _loadFeaturedWithImages();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hint = _searchMode == 0
        ? AppStrings.t('search_offline_hint')
        : _searchMode == 1
            ? AppStrings.t('search_wiki_hint')
            : AppStrings.t('search_gbif_hint');

    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.t('app_title')),
        actions: [
          IconButton(
            icon: const Icon(Icons.health_and_safety_outlined),
            tooltip: AppStrings.t('tab_doctor'),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const LiveScannerScreen(startInDoctorMode: true),
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: AppStrings.t('settings'),
            onPressed: () => showSettingsSheet(context),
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
                fillColor: isDark ? const Color(0xFF1B241D) : Colors.white,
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
                      onPressed: () => _searchItems(_searchController.text),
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
                      _items = OfflineTreeDatabase.search(
                        val,
                        categoryFilter: _categoryFilter,
                        limit: 80,
                      );
                    });
                  }
                }
              },
              onSubmitted: _searchItems,
            ),
          ),
          // Smart Category Filter Bar
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                _catChip('all', AppStrings.t('cat_all'), Icons.apps),
                _catChip('tree', AppStrings.t('cat_tree'), Icons.park),
                _catChip('fruit', AppStrings.t('cat_fruit'), Icons.local_florist),
                _catChip(
                    'vegetable', AppStrings.t('cat_vegetable'), Icons.spa),
                _catChip('medicinal', AppStrings.t('cat_medicinal'),
                    Icons.local_hospital_outlined),
              ],
            ),
          ),
          const SizedBox(height: 6),
          // Search Engine Mode Selector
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
                          _searchItems(_searchController.text);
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
                          _searchItems(_searchController.text);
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
                          _searchItems(_searchController.text);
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
                color: isDark
                    ? const Color(0xFF33290F)
                    : Colors.amber.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark
                      ? Colors.amber.shade700
                      : Colors.amber.shade200,
                ),
              ),
              child: Text(
                AppStrings.t('offline_notice'),
                style: const TextStyle(fontSize: 12),
              ),
            ),
          const SizedBox(height: 6),
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: _quickChipsForCategory()
                  .map((name) => Padding(
                        padding: const EdgeInsets.only(right: 8.0),
                        child: ActionChip(
                          label: Text(name, style: const TextStyle(fontSize: 12)),
                          onPressed: () {
                            _searchController.text = name;
                            _searchItems(name);
                          },
                        ),
                      ))
                  .toList(),
            ),
          ),
          if (_showingFeatured && OfflineTreeDatabase.isLoaded)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  '${AppStrings.t('offline_ready_prefix')}: ${OfflineTreeDatabase.totalCount}',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: isDark
                        ? Colors.green.shade300
                        : Colors.green.shade900,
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
                : _items.isEmpty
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
                        itemCount: _items.length,
                        itemBuilder: (context, index) =>
                            _TreeCard(tree: _items[index]),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _catChip(String value, String label, IconData icon) {
    final selected = _categoryFilter == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        avatar: Icon(icon, size: 16),
        label: Text(label),
        selected: selected,
        onSelected: (_) => _selectCategory(value),
      ),
    );
  }
}

class ScanHistoryScreen extends StatefulWidget {
  const ScanHistoryScreen({super.key});

  @override
  State<ScanHistoryScreen> createState() => _ScanHistoryScreenState();
}

class _ScanHistoryScreenState extends State<ScanHistoryScreen> {
  List<ScanHistoryEntry> _entries = [];

  @override
  void initState() {
    super.initState();
    ScanHistoryStorage.revisionNotifier.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    ScanHistoryStorage.revisionNotifier.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final list = await ScanHistoryStorage.getHistory();
    if (mounted) setState(() => _entries = list);
  }

  String _formatDate(String iso) {
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$dd/$mm/${dt.year} • $hh:$min';
  }

  void _openHistoryItem(ScanHistoryEntry entry) {
    if (entry.scanType == 'disease') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => DiseaseReportScreen(
            diagnosis: DiseaseDiagnosis(
              plantName: entry.scientificName.isNotEmpty
                  ? entry.scientificName
                  : 'Scanned Plant',
              diseaseName: entry.title,
              healthStatus: entry.healthStatus ?? 'Mild Stress',
              healthScore: entry.healthScore ?? 70,
              symptoms: entry.symptoms ?? 'Logged leaf scan.',
              causes: entry.causes ?? 'Environmental or microbial factor.',
              treatment: entry.treatment ?? 'Inspect foliage and apply neem oil care.',
              prevention: entry.prevention ?? 'Maintain balanced watering and sunlight.',
              source: entry.source,
              localImagePath: entry.localImagePath,
            ),
          ),
        ),
      );
      return;
    }

    final localMatch = OfflineTreeDatabase.findExact(entry.scientificName) ??
        OfflineTreeDatabase.findExact(entry.title);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TreeDetailScreen(
          tree: (localMatch ??
                  TreeItem(
                    title: entry.title,
                    scientificName: entry.scientificName,
                    subtitle: '${entry.source} scan',
                    category: entry.category ?? 'tree',
                  ))
              .copyWith(
            assetImage: entry.assetImage ?? localMatch?.assetImage,
            localImagePath: entry.localImagePath,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.t('history')),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: AppStrings.t('settings'),
            onPressed: () => showSettingsSheet(context, onHistoryCleared: _load),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _entries.isEmpty
            ? ListView(
                children: [
                  const SizedBox(height: 120),
                  Icon(
                    Icons.history,
                    size: 64,
                    color: isDark ? Colors.white38 : Colors.grey,
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Text(
                      AppStrings.t('history_empty'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15,
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                    ),
                  ),
                ],
              )
            : ListView.builder(
                padding: const EdgeInsets.only(bottom: 84, top: 8),
                itemCount: _entries.length,
                itemBuilder: (context, index) {
                  final entry = _entries[index];
                  final isDisease = entry.scanType == 'disease';
                  final statusColor = entry.healthStatus == 'Healthy'
                      ? Colors.green
                      : entry.healthStatus == 'Disease Risk'
                          ? Colors.redAccent
                          : Colors.orange;

                  return Card(
                    margin:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsets.all(10),
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: _historyThumb(entry, isDisease),
                      ),
                      title: Text(
                        entry.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (entry.scientificName.isNotEmpty)
                            Text(
                              entry.scientificName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontStyle: isDisease
                                    ? FontStyle.normal
                                    : FontStyle.italic,
                              ),
                            ),
                          const SizedBox(height: 3),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: (isDisease
                                          ? statusColor
                                          : const Color(0xFF2E7D32))
                                      .withAlpha(41),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  isDisease
                                      ? '${entry.healthStatus ?? 'Check'} (${entry.healthScore ?? 70}%)'
                                      : '${entry.confidence.toStringAsFixed(0)}% • ${entry.source}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: isDisease
                                        ? statusColor
                                        : (isDark
                                            ? Colors.green.shade300
                                            : const Color(0xFF1B5E20)),
                                  ),
                                ),
                              ),
                              Text(
                                _formatDate(entry.timestampIso),
                                style: const TextStyle(fontSize: 11),
                              ),
                            ],
                          ),
                        ],
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline, size: 20),
                        onPressed: () =>
                            ScanHistoryStorage.removeEntry(entry.id),
                      ),
                      onTap: () => _openHistoryItem(entry),
                    ),
                  );
                },
              ),
      ),
    );
  }

  Widget _historyThumb(ScanHistoryEntry entry, bool isDisease) {
    if (entry.localImagePath != null &&
        File(entry.localImagePath!).existsSync()) {
      return Image.file(
        File(entry.localImagePath!),
        width: 58,
        height: 58,
        fit: BoxFit.cover,
      );
    }
    if (entry.assetImage != null) {
      return Image.asset(
        entry.assetImage!,
        width: 58,
        height: 58,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _fallbackThumb(isDisease),
      );
    }
    return _fallbackThumb(isDisease);
  }

  Widget _fallbackThumb(bool isDisease) {
    return Container(
      width: 58,
      height: 58,
      color: isDisease
          ? Colors.orange.withAlpha(46)
          : Colors.green.withAlpha(41),
      child: Icon(
        isDisease ? Icons.health_and_safety : Icons.eco,
        color: isDisease ? Colors.orange : const Color(0xFF2E7D32),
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
    LocalTreeStorage.favoritesRevisionNotifier.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    LocalTreeStorage.favoritesRevisionNotifier.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final list = await LocalTreeStorage.getFavorites();
    if (mounted) setState(() => _saved = list);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.t('saved')),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: AppStrings.t('settings'),
            onPressed: () => showSettingsSheet(context),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _saved.isEmpty
            ? ListView(
                children: [
                  const SizedBox(height: 120),
                  Icon(
                    Icons.bookmark_border,
                    size: 64,
                    color: isDark ? Colors.white38 : Colors.grey,
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Text(
                      AppStrings.t('saved_empty'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15,
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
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

  Color _badgeColor() {
    switch (tree.category) {
      case 'fruit':
        return Colors.deepOrange;
      case 'vegetable':
        return Colors.teal;
      default:
        return const Color(0xFF2E7D32);
    }
  }

  String _badgeLabel() {
    switch (tree.category) {
      case 'fruit':
        return AppStrings.t('cat_fruit');
      case 'vegetable':
        return AppStrings.t('cat_vegetable');
      default:
        return AppStrings.t('cat_tree');
    }
  }

  IconData _placeholderIcon() {
    switch (tree.category) {
      case 'fruit':
        return Icons.local_florist;
      case 'vegetable':
        return Icons.spa;
      default:
        return Icons.park;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final badgeCol = _badgeColor();

    return Card(
      elevation: 1,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ListTile(
        contentPadding: const EdgeInsets.all(10),
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: _buildCardImage(isDark),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                tree.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: badgeCol.withAlpha(((isDark ? 0.25 : 0.12) * 255).round()),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                _badgeLabel(),
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white70 : badgeCol,
                ),
              ),
            ),
          ],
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
                  color: isDark ? Colors.green.shade300 : Colors.green.shade800,
                ),
              ),
            if (tree.region != null)
              Text(
                '${AppStrings.t('native_prefix')}: ${tree.region}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.white60 : Colors.grey.shade700,
                ),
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

  Widget _buildCardImage(bool isDark) {
    Widget offlineImg() {
      if (tree.assetImage != null) {
        return Image.asset(
          tree.assetImage!,
          width: 60,
          height: 60,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _localOrPlaceholder(isDark),
        );
      }
      return _localOrPlaceholder(isDark);
    }

    if (tree.imageUrl != null) {
      return Image.network(
        tree.imageUrl!,
        headers: kWikiHeaders,
        width: 60,
        height: 60,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => offlineImg(),
      );
    }
    return offlineImg();
  }

  Widget _localOrPlaceholder(bool isDark) {
    if (tree.localImagePath != null && File(tree.localImagePath!).existsSync()) {
      return Image.file(
        File(tree.localImagePath!),
        width: 60,
        height: 60,
        fit: BoxFit.cover,
      );
    }
    return Container(
      width: 60,
      height: 60,
      color: isDark ? const Color(0xFF1E2D20) : Colors.green.shade50,
      child: Icon(
        _placeholderIcon(),
        color: isDark ? Colors.green.shade300 : const Color(0xFF1B5E20),
        size: 30,
      ),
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
  String? _assetImage;
  String? _localImagePath;
  String _displayTitle = '';
  String _scientificName = '';
  String _family = 'N/A';
  String _genus = 'N/A';
  String _order = 'N/A';
  String _category = 'tree';
  bool _isMedicinal = false;
  String? _region;
  String? _height;
  String? _lifespan;
  String? _uses;
  String? _nutrition;
  String _benefits = '';
  String _sideEffects = '';
  bool _isLoading = true;
  bool _isSaved = false;
  String _loadedLang = AppStrings.code;

  @override
  void initState() {
    super.initState();
    final localMatch =
        OfflineTreeDatabase.findExact(widget.tree.title) ??
            OfflineTreeDatabase.findExact(widget.tree.scientificName);

    _displayTitle = widget.tree.title;
    _scientificName = widget.tree.scientificName.isNotEmpty
        ? widget.tree.scientificName
        : (localMatch?.scientificName ?? widget.tree.title);
    _imageUrl = widget.tree.imageUrl;
    _assetImage = widget.tree.assetImage ??
        localMatch?.assetImage ??
        OfflineTreeDatabase.findAssetImage(_scientificName) ??
        OfflineTreeDatabase.findAssetImage(_displayTitle);
    _localImagePath = widget.tree.localImagePath;
    _family = widget.tree.family ?? localMatch?.family ?? 'N/A';
    _genus = widget.tree.genus ?? localMatch?.genus ?? 'N/A';
    _order = widget.tree.order ?? localMatch?.order ?? 'N/A';
    _category = localMatch?.category ?? widget.tree.category;
    _isMedicinal = widget.tree.isMedicinal || (localMatch?.isMedicinal ?? false);
    _region = widget.tree.region ?? localMatch?.region;
    _height = widget.tree.height ?? localMatch?.height;
    _lifespan = widget.tree.lifespan ?? localMatch?.lifespan;
    _uses = widget.tree.uses ?? localMatch?.uses;
    _nutrition = widget.tree.nutrition ?? localMatch?.nutrition;

    final mergedForHealth = widget.tree.copyWith(
      benefits: widget.tree.benefits ?? localMatch?.benefits,
      sideEffects: widget.tree.sideEffects ?? localMatch?.sideEffects,
      category: _category,
    );
    _benefits = OfflineTreeDatabase.defaultBenefitsFor(mergedForHealth);
    _sideEffects = OfflineTreeDatabase.defaultSideEffectsFor(mergedForHealth);

    final offlineText =
        widget.tree.offlineSummary ?? localMatch?.offlineSummary;
    if (offlineText != null && offlineText.isNotEmpty) {
      _sections = [_ArticleSection(body: offlineText)];
    }

    AppStrings.langNotifier.addListener(_onLanguageChanged);
    _initDetails();
  }

  @override
  void dispose() {
    AppStrings.langNotifier.removeListener(_onLanguageChanged);
    super.dispose();
  }

  void _onLanguageChanged() {
    if (!mounted) return;
    if (AppStrings.code != _loadedLang) {
      _loadedLang = AppStrings.code;
      setState(() => _isLoading = true);
      _initDetails();
    }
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
          : (_sections.isNotEmpty ? _sections.first.body : 'Saved item'),
      category: _category,
      isMedicinal: _isMedicinal,
      region: _region,
      height: _height,
      lifespan: _lifespan,
      uses: _uses,
      nutrition: _nutrition,
      benefits: _benefits,
      sideEffects: _sideEffects,
      offlineSummary: widget.tree.offlineSummary ??
          (_sections.isNotEmpty ? _sections.first.body : null),
      imageUrl: _imageUrl,
      assetImage: _assetImage,
      localImagePath: _localImagePath,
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

    return sections.length > 6 ? sections.sublist(0, 6) : sections;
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
      final searchUrl = Uri.https('$langCode.wikipedia.org', '/w/api.php', {
        'action': 'query',
        'format': 'json',
        'list': 'search',
        'srsearch': query,
        'srnamespace': '0',
        'srlimit': '1',
      });
      final resp =
          await http.get(searchUrl, headers: kWikiHeaders).timeout(kApiTimeout);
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
      final url = Uri.https('$langCode.wikipedia.org', '/w/api.php', {
        'action': 'query',
        'format': 'json',
        'redirects': '1',
        'prop': 'extracts|pageimages',
        'explaintext': '1',
        'exsectionformat': 'wiki',
        'piprop': 'thumbnail',
        'pithumbsize': '1000',
        'titles': title,
      });
      final response =
          await http.get(url, headers: kWikiHeaders).timeout(kApiTimeout);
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
      final url = Uri.https('api.gbif.org', '/v1/species/match', {
        'name': queryName,
        'kingdom': 'Plantae',
      });
      final response = await http.get(url).timeout(kApiTimeout);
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
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Text(_displayTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.share),
            tooltip: AppStrings.t('share_card'),
            onPressed: _showShareCardSheet,
          ),
          IconButton(
            icon: Icon(_isSaved ? Icons.bookmark : Icons.bookmark_border),
            onPressed: _toggleSave,
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => showSettingsSheet(context),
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
              child: _buildHeroImage(isDark),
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
                    color:
                        isDark ? Colors.green.shade300 : Colors.green.shade800,
                  ),
                ),
              ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                Chip(
                  avatar: Icon(
                    _category == 'fruit'
                        ? Icons.local_florist
                        : _category == 'vegetable'
                            ? Icons.spa
                            : Icons.park,
                    size: 16,
                  ),
                  label: Text(
                    _category == 'fruit'
                        ? AppStrings.t('cat_fruit')
                        : _category == 'vegetable'
                            ? AppStrings.t('cat_vegetable')
                            : AppStrings.t('cat_tree'),
                  ),
                ),
                if (_isMedicinal)
                  Chip(
                    avatar:
                        const Icon(Icons.local_hospital_outlined, size: 16),
                    label: Text(AppStrings.t('cat_medicinal')),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            // Key Nutrients Card
            if (_nutrition != null && _nutrition!.isNotEmpty)
              Card(
                elevation: 0,
                color: isDark
                    ? const Color(0xFF172731)
                    : Colors.blue.shade50,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.science_outlined,
                            size: 18,
                            color: isDark
                                ? Colors.lightBlue.shade200
                                : Colors.blue.shade800,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            AppStrings.t('nutrition_title'),
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _nutrition!,
                        style: const TextStyle(fontSize: 14, height: 1.5),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 10),
            // Benefits (Fayde) Card
            Card(
              elevation: 0,
              color: isDark
                  ? const Color(0xFF15291A)
                  : Colors.green.shade50,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(
                  color: isDark
                      ? Colors.green.shade800
                      : Colors.green.shade200,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.thumb_up_alt_outlined,
                          size: 18,
                          color: isDark
                              ? Colors.green.shade300
                              : const Color(0xFF1B5E20),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            AppStrings.t('benefits_title'),
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? Colors.green.shade200
                                  : Colors.green.shade900,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _benefits,
                      style: const TextStyle(fontSize: 14.5, height: 1.55),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            // Side Effects & Precautions (Nuksan) Card
            Card(
              elevation: 0,
              color: isDark
                  ? const Color(0xFF2D1E17)
                  : Colors.orange.shade50,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(
                  color: isDark
                      ? Colors.deepOrange.shade700
                      : Colors.orange.shade200,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          size: 19,
                          color: isDark
                              ? Colors.orange.shade300
                              : Colors.deepOrange.shade800,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            AppStrings.t('side_effects_title'),
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? Colors.orange.shade200
                                  : Colors.deepOrange.shade900,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _sideEffects,
                      style: const TextStyle(fontSize: 14.5, height: 1.55),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            _buildCareAndSafetyCard(isDark),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _openAskBotanaForItem,
                icon: const Icon(Icons.question_answer_outlined),
                label: Text('${AppStrings.t('ask_ai_title')} — $_displayTitle'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (_region != null ||
                _height != null ||
                _lifespan != null ||
                _uses != null)
              Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(
                    color: isDark
                        ? Colors.white12
                        : Colors.green.shade100,
                  ),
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
                      if (_region != null)
                        _infoRow(AppStrings.t('region'), _region!),
                      if (_height != null)
                        _infoRow(AppStrings.t('height'), _height!),
                      if (_lifespan != null)
                        _infoRow(AppStrings.t('lifespan'), _lifespan!),
                      if (_uses != null)
                        _infoRow(AppStrings.t('uses'), _uses!),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(
                  color: isDark ? Colors.white12 : Colors.green.shade100,
                ),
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
                            color: isDark
                                ? Colors.green.shade300
                                : Colors.green.shade900,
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

  Widget _buildHeroImage(bool isDark) {
    Widget offlineHero() {
      if (_assetImage != null) {
        return Image.asset(
          _assetImage!,
          height: 240,
          width: double.infinity,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _localOrPlaceholder(isDark),
        );
      }
      return _localOrPlaceholder(isDark);
    }

    if (_imageUrl != null) {
      return Image.network(
        _imageUrl!,
        headers: kWikiHeaders,
        height: 240,
        width: double.infinity,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => offlineHero(),
      );
    }
    return offlineHero();
  }

  Widget _localOrPlaceholder(bool isDark) {
    if (_localImagePath != null && File(_localImagePath!).existsSync()) {
      return Image.file(
        File(_localImagePath!),
        height: 240,
        width: double.infinity,
        fit: BoxFit.cover,
      );
    }
    return Container(
      height: 190,
      width: double.infinity,
      color: isDark ? const Color(0xFF1A251C) : Colors.green.shade50,
      child: Icon(
        _category == 'fruit'
            ? Icons.local_florist
            : _category == 'vegetable'
                ? Icons.spa
                : Icons.park,
        size: 84,
        color: isDark ? Colors.green.shade300 : const Color(0xFF1B5E20),
      ),
    );
  }

  TreeItem _currentMergedItem() {
    return TreeItem(
      title: _displayTitle,
      scientificName: _scientificName,
      subtitle: widget.tree.subtitle,
      category: _category,
      isMedicinal: _isMedicinal,
      region: _region,
      height: _height,
      lifespan: _lifespan,
      uses: _uses,
      nutrition: _nutrition,
      benefits: _benefits,
      sideEffects: _sideEffects,
      offlineSummary: widget.tree.offlineSummary,
      imageUrl: _imageUrl,
      assetImage: _assetImage,
      localImagePath: _localImagePath,
      family: _family,
      genus: _genus,
      order: _order,
    );
  }

  Widget _buildCareAndSafetyCard(bool isDark) {
    final item = _currentMergedItem();
    final care = BotanaCareHelper.getCareAndSafety(item);
    final safetyColor = care.safetyLevel == 'Generally Safe'
        ? Colors.green
        : care.safetyLevel == 'Caution Required'
            ? Colors.redAccent
            : Colors.orange;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isDark ? Colors.white12 : Colors.teal.shade100,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.pets, size: 18, color: Color(0xFF2E7D32)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    AppStrings.t('care_safety_title'),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: safetyColor.withAlpha(38),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: safetyColor),
                  ),
                  child: Text(
                    care.safetyLevel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: safetyColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _infoRow(AppStrings.t('pet_child_safety'), care.safetyNote),
            _infoRow(AppStrings.t('sunlight'), care.sunlight),
            _infoRow(AppStrings.t('watering'), care.watering),
            _infoRow(AppStrings.t('soil'), care.soil),
          ],
        ),
      ),
    );
  }

  void _showShareCardSheet() {
    final item = _currentMergedItem();
    final care = BotanaCareHelper.getCareAndSafety(item);
    final shareText = BotanaCareHelper.buildWhatsAppShareText(item);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF1B5E20), Color(0xFF2E7D32)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.eco, color: Colors.greenAccent),
                          const SizedBox(width: 8),
                          const Text(
                            'BOTANA CARD',
                            style: TextStyle(
                              color: Colors.greenAccent,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.1,
                              fontSize: 11.5,
                            ),
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.white24,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              care.safetyLevel,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        item.title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        item.scientificName,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontStyle: FontStyle.italic,
                          fontSize: 13.5,
                        ),
                      ),
                      if (item.nutrition != null &&
                          item.nutrition!.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          'Nutrients: ${item.nutrition!}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.black26,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'Fayde: ${item.benefits ?? _benefits}',
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                            height: 1.4,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color.fromRGBO(255, 152, 0, 0.22),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'Savdhani: ${item.sideEffects ?? _sideEffects}',
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: shareText));
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(AppStrings.t('copied_toast')),
                          duration: const Duration(seconds: 2),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.content_copy),
                  label: Text(AppStrings.t('copy_whatsapp')),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1B5E20),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openAskBotanaForItem() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AskBotanaScreen(contextItem: _currentMergedItem()),
      ),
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

class DiseaseReportScreen extends StatelessWidget {
  final DiseaseDiagnosis diagnosis;
  const DiseaseReportScreen({super.key, required this.diagnosis});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final statusColor = diagnosis.healthStatus == 'Healthy'
        ? Colors.green
        : diagnosis.healthStatus == 'Disease Risk'
            ? Colors.redAccent
            : Colors.orange;

    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.t('health_report')),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (diagnosis.localImagePath != null &&
                File(diagnosis.localImagePath!).existsSync())
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.file(
                  File(diagnosis.localImagePath!),
                  height: 220,
                  width: double.infinity,
                  fit: BoxFit.cover,
                ),
              ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        diagnosis.diseaseName,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${diagnosis.plantName} • ${diagnosis.source}',
                        style: TextStyle(
                          fontSize: 13.5,
                          color: isDark ? Colors.white70 : Colors.black54,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: statusColor.withAlpha(41),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: statusColor),
                  ),
                  child: Column(
                    children: [
                      Text(
                        '${diagnosis.healthScore}%',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: statusColor,
                        ),
                      ),
                      Text(
                        diagnosis.healthStatus,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: statusColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _reportCard(
              context,
              Icons.visibility_outlined,
              AppStrings.t('symptoms'),
              diagnosis.symptoms,
              Colors.blue,
            ),
            _reportCard(
              context,
              Icons.help_outline,
              AppStrings.t('causes'),
              diagnosis.causes,
              Colors.orange,
            ),
            _reportCard(
              context,
              Icons.healing_outlined,
              AppStrings.t('treatment'),
              diagnosis.treatment,
              Colors.green,
            ),
            _reportCard(
              context,
              Icons.shield_outlined,
              AppStrings.t('prevention'),
              diagnosis.prevention,
              Colors.teal,
            ),
          ],
        ),
      ),
    );
  }

  Widget _reportCard(
    BuildContext context,
    IconData icon,
    String title,
    String body,
    Color accent,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: accent.withAlpha(((isDark ? 0.45 : 0.3) * 255).round())),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 19, color: accent),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(body, style: const TextStyle(fontSize: 14.5, height: 1.55)),
          ],
        ),
      ),
    );
  }
}

class LiveScannerScreen extends StatefulWidget {
  final bool startInDoctorMode;
  const LiveScannerScreen({super.key, this.startInDoctorMode = false});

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
  bool _isDoctorMode = false;
  bool _isProcessingFrame = false;
  bool _isAiBoosting = false;
  bool _torchOn = false;
  DateTime _lastInference = DateTime.fromMillisecondsSinceEpoch(0);
  int _emptyFrameCount = 0;
  String? _lastScannedImagePath;

  String _statusText = '';
  List<ScanPrediction> _predictions = [];

  @override
  void initState() {
    super.initState();
    _isDoctorMode = widget.startInDoctorMode;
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
      OfflineTreeDatabase.ensureLoaded(),
      _classifier.initialize(),
      _initCamera(),
    ]);
    if (!mounted) return;
    setState(() {
      if (_isDoctorMode) {
        _statusText = AppStrings.t('doctor_ready');
      } else if (_classifier.isReady) {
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
        ResolutionPreset.high,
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
      try {
        await controller.setFocusMode(FocusMode.auto);
      } catch (_) {}
      try {
        await controller.setExposureMode(ExposureMode.auto);
      } catch (_) {}

      _cameraController = controller;
      setState(() => _cameraReady = true);
      if (!_isDoctorMode && _isLiveScanning) {
        await _startLiveStream();
      }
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
    if (_isDoctorMode ||
        !_isLiveScanning ||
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
            _emptyFrameCount = 0;
            _lastScannedImagePath = null;
            _predictions = preds;
            _statusText = AppStrings.t('scanner_live_found');
          } else {
            _emptyFrameCount++;
            final isShowingOffline = _predictions.isNotEmpty &&
                _predictions.first.source == 'Offline AI';
            if (_emptyFrameCount >= 2 && isShowingOffline) {
              _predictions = [];
              _statusText = AppStrings.t('scanner_ready');
            }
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

  Future<void> _switchScannerMode(bool doctor) async {
    if (_isDoctorMode == doctor) return;
    setState(() {
      _isDoctorMode = doctor;
      _predictions = [];
      _statusText = doctor
          ? AppStrings.t('doctor_ready')
          : AppStrings.t('scanner_ready');
    });
    if (doctor) {
      await _stopStreamQuietly();
    } else if (_isLiveScanning) {
      _classifier.resetSmoothing();
      _emptyFrameCount = 0;
      await _startLiveStream();
    }
  }

  Future<void> _logIdentifyHistory(ScanPrediction pred, String? photoPath) async {
    await ScanHistoryStorage.addEntry(
      ScanHistoryEntry(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        scanType: 'identify',
        title: pred.commonName,
        scientificName: pred.scientificName,
        confidence: pred.confidence,
        source: pred.source,
        timestampIso: DateTime.now().toIso8601String(),
        category: pred.category,
        localImagePath: photoPath ?? pred.localImagePath,
        assetImage: pred.assetImage,
      ),
    );
  }

  Future<void> _logDiseaseHistory(DiseaseDiagnosis diag) async {
    await ScanHistoryStorage.addEntry(
      ScanHistoryEntry(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        scanType: 'disease',
        title: diag.diseaseName,
        scientificName: diag.plantName,
        confidence: diag.healthScore.toDouble(),
        source: diag.source,
        timestampIso: DateTime.now().toIso8601String(),
        localImagePath: diag.localImagePath,
        healthStatus: diag.healthStatus,
        healthScore: diag.healthScore,
        symptoms: diag.symptoms,
        causes: diag.causes,
        treatment: diag.treatment,
        prevention: diag.prevention,
      ),
    );
  }

  Future<void> _runPrimaryActionFromCamera() async {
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
      await Future.delayed(const Duration(milliseconds: 80));
      if (!mounted || _cameraController == null || !_cameraController!.value.isInitialized) return;
      final xfile = await _cameraController!.takePicture();
      final file = File(xfile.path);
      _lastScannedImagePath = file.path;

      if (_isDoctorMode) {
        await _runDiseaseDiagnosis(file);
        return;
      }

      final onlinePreds = await _callGeminiWorker(file);
      if (!mounted) return;

      if (onlinePreds.isNotEmpty) {
        await _logIdentifyHistory(onlinePreds.first, file.path);
        setState(() {
          _predictions = onlinePreds;
          _isLiveScanning = false;
          _statusText = AppStrings.t('scanner_gemini_done');
        });
      } else {
        final offlinePreds = await _classifier.classifyImageFile(file);
        if (!mounted) return;
        if (offlinePreds.isNotEmpty) {
          await _logIdentifyHistory(offlinePreds.first, file.path);
        }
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
        if (!_isDoctorMode && _isLiveScanning) {
          await _startLiveStream();
        }
      }
    }
  }

  Future<void> _runDiseaseDiagnosis(File file) async {
    // 1. Try quick offline plant name identification first for context
    String? detectedPlant;
    try {
      final quick = await _classifier.classifyImageFile(file);
      if (quick.isNotEmpty) detectedPlant = quick.first.commonName;
    } catch (_) {}

    // 2. Try online Gemini Plant Doctor if worker supports it
    DiseaseDiagnosis? diagnosis = await _callGeminiDiseaseWorker(file);

    // 3. Fallback seamlessly to On-Device Offline Plant Doctor
    final DiseaseDiagnosis finalDiagnosis = diagnosis ??
        await OfflineDiseaseAnalyzer.analyzeLeafFile(
          file,
          detectedPlantName: detectedPlant,
        );

    await _logDiseaseHistory(finalDiagnosis);
    if (!mounted) return;
    setState(() {
      _isAiBoosting = false;
      _statusText = AppStrings.t('doctor_ready');
    });

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DiseaseReportScreen(diagnosis: finalDiagnosis),
      ),
    );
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
      if (!_isDoctorMode && _isLiveScanning) await _startLiveStream();
      return;
    }

    final file = File(picked.path);
    _lastScannedImagePath = file.path;
    setState(() {
      _isAiBoosting = true;
      _isLiveScanning = false;
      _statusText = AppStrings.t('scanner_boosting');
    });

    if (_isDoctorMode) {
      try {
        await _runDiseaseDiagnosis(file);
      } catch (_) {
        if (mounted) {
          setState(() {
            _isAiBoosting = false;
            _statusText = AppStrings.t('doctor_ready');
          });
        }
      }
      return;
    }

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

    final top = onlinePreds.isNotEmpty
        ? onlinePreds.first
        : (offlinePreds.isNotEmpty ? offlinePreds.first : null);
    if (top != null) {
      await _logIdentifyHistory(top, file.path);
    }
  }

  Future<DiseaseDiagnosis?> _callGeminiDiseaseWorker(File imageFile) async {
    try {
      final bytes = await imageFile.readAsBytes();
      final isPng = imageFile.path.toLowerCase().endsWith('.png');
      final response = await http
          .post(
            Uri.https(kScannerWorkerHost, '/'),
            headers: const {'Content-Type': 'application/json'},
            body: json.encode({
              'imageBase64': base64Encode(bytes),
              'mimeType': isPng ? 'image/png' : 'image/jpeg',
              'mode': 'disease',
              'organ': 'leaf',
              'language': AppStrings.current.englishName,
            }),
          )
          .timeout(const Duration(seconds: 20));

      if (response.statusCode != 200) return null;
      final data = json.decode(response.body);
      if (data is! Map) return null;

      final d = data['disease'];
      if (d is Map && d['diseaseName'] != null) {
        return DiseaseDiagnosis(
          plantName: d['plantName']?.toString() ?? 'Scanned Plant',
          diseaseName: d['diseaseName'].toString(),
          healthStatus: d['healthStatus']?.toString() ?? 'Mild Stress',
          healthScore: asInt(d['healthScore'], 70).clamp(10, 100),
          symptoms: d['symptoms']?.toString() ?? 'Observed leaf signs.',
          causes: d['causes']?.toString() ?? 'Possible environmental or microbial stress.',
          treatment: d['treatment']?.toString() ?? 'Use organic neem oil and proper drainage.',
          prevention: d['prevention']?.toString() ?? 'Avoid overwatering and wet foliage.',
          source: 'Gemini Plant Doctor',
          localImagePath: imageFile.path,
        );
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<List<ScanPrediction>> _callGeminiWorker(File imageFile) async {
    try {
      final bytes = await imageFile.readAsBytes();
      final isPng = imageFile.path.toLowerCase().endsWith('.png');
      final response = await http
          .post(
            Uri.https(kScannerWorkerHost, '/'),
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
        final offlineRec = OfflineTreeDatabase.findExact(common) ??
            OfflineTreeDatabase.findExact(sci);
        out.add(ScanPrediction(
          commonName: common.isNotEmpty ? common : sci,
          scientificName: sci.isNotEmpty ? sci : common,
          confidence: asInt(item['confidence'], 80).toDouble(),
          source: 'Gemini AI',
          category: offlineRec?.category ?? 'tree',
          family: item['family']?.toString() ?? offlineRec?.family,
          genus: item['genus']?.toString() ?? offlineRec?.genus,
          order: item['order']?.toString() ?? offlineRec?.order,
          shortInfo: item['shortInfo']?.toString() ?? offlineRec?.subtitle,
          nutrition: offlineRec?.nutrition,
          benefits: offlineRec?.benefits,
          sideEffects: offlineRec?.sideEffects,
          assetImage: offlineRec?.assetImage ??
              OfflineTreeDatabase.findAssetImage(sci) ??
              OfflineTreeDatabase.findAssetImage(common),
          localImagePath: imageFile.path,
        ));
      }
      return out;
    } catch (_) {
      return [];
    }
  }

  Future<void> _openPrediction(ScanPrediction pred) async {
    String? photoPath = pred.localImagePath ?? _lastScannedImagePath;
    final bundledAsset = pred.assetImage ??
        OfflineTreeDatabase.findAssetImage(pred.scientificName) ??
        OfflineTreeDatabase.findAssetImage(pred.commonName);

    await _stopStreamQuietly();
    if (photoPath == null &&
        _cameraController != null &&
        _cameraController!.value.isInitialized) {
      try {
        final snap = await _cameraController!.takePicture();
        photoPath = snap.path;
      } catch (_) {}
    }

    if (pred.source == 'Offline AI') {
      await _logIdentifyHistory(pred, photoPath);
    }

    final localMatch = OfflineTreeDatabase.findExact(pred.commonName) ??
        OfflineTreeDatabase.findExact(pred.scientificName);

    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TreeDetailScreen(
          tree: TreeItem(
            title: pred.commonName,
            scientificName: pred.scientificName,
            subtitle: pred.shortInfo ?? localMatch?.subtitle ?? '',
            category: localMatch?.category ?? pred.category,
            isMedicinal: localMatch?.isMedicinal ?? false,
            region: localMatch?.region,
            height: localMatch?.height,
            lifespan: localMatch?.lifespan,
            uses: localMatch?.uses,
            nutrition: pred.nutrition ?? localMatch?.nutrition,
            benefits: pred.benefits ?? localMatch?.benefits,
            sideEffects: pred.sideEffects ?? localMatch?.sideEffects,
            offlineSummary: localMatch?.offlineSummary,
            assetImage: bundledAsset,
            localImagePath: photoPath,
            family: pred.family ?? localMatch?.family,
            genus: pred.genus ?? localMatch?.genus,
            order: pred.order ?? localMatch?.order,
          ),
        ),
      ),
    );
    if (mounted && !_isDoctorMode && _isLiveScanning) {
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
                    color: _isDoctorMode
                        ? const Color.fromRGBO(255, 183, 77, 0.9)
                        : _isLiveScanning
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
                            _isDoctorMode
                                ? Icons.health_and_safety
                                : _isLiveScanning
                                    ? Icons.offline_bolt
                                    : Icons.pause_circle,
                            color: _isDoctorMode
                                ? Colors.orangeAccent
                                : _isLiveScanning
                                    ? Colors.greenAccent
                                    : Colors.amberAccent,
                            size: 18,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              _isDoctorMode
                                  ? AppStrings.t('doctor_badge')
                                  : _isLiveScanning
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
                  if (!_isDoctorMode) ...[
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
                            _classifier.resetSmoothing();
                            _emptyFrameCount = 0;
                            await _startLiveStream();
                          } else {
                            await _stopStreamQuietly();
                          }
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 18),
              decoration: const BoxDecoration(
                color: Color.fromRGBO(0, 0, 0, 0.86),
                borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Identify / Plant Doctor Mode Switcher
                    Row(
                      children: [
                        Expanded(
                          child: ChoiceChip(
                            label: Center(
                                child: Text(AppStrings.t('tab_identify'))),
                            selected: !_isDoctorMode,
                            onSelected: (_) => _switchScannerMode(false),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ChoiceChip(
                            label: Center(
                                child: Text(AppStrings.t('tab_doctor'))),
                            selected: _isDoctorMode,
                            onSelected: (_) => _switchScannerMode(true),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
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
                    if (!_isDoctorMode && _predictions.isNotEmpty)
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
                                : _runPrimaryActionFromCamera,
                            icon: Icon(_isDoctorMode
                                ? Icons.health_and_safety
                                : Icons.auto_awesome),
                            label: Text(_isDoctorMode
                                ? AppStrings.t('check_disease')
                                : AppStrings.t('ai_deep_scan')),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _isDoctorMode
                                  ? Colors.deepOrange.shade700
                                  : const Color(0xFF2E7D32),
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


// ============================================================================
// BOTANA v4.0.0 SMART TOOLS HUB & UPGRADE SCREENS
// ============================================================================

class BotanaToolsHubScreen extends StatelessWidget {
  const BotanaToolsHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tools = [
      _ToolTileData(
        title: AppStrings.t('health_goals'),
        subtitle: AppStrings.t('health_goals_sub'),
        icon: Icons.favorite_outline,
        color: Colors.redAccent,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const HealthGoalScreen()),
        ),
      ),
      _ToolTileData(
        title: AppStrings.t('compare_title'),
        subtitle: AppStrings.t('compare_sub'),
        icon: Icons.compare_arrows,
        color: Colors.indigo,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const CompareItemsScreen()),
        ),
      ),
      _ToolTileData(
        title: AppStrings.t('seasonal_title'),
        subtitle: AppStrings.t('seasonal_sub'),
        icon: Icons.calendar_today,
        color: Colors.deepOrange,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const SeasonalGuideScreen()),
        ),
      ),
      _ToolTileData(
        title: AppStrings.t('my_garden'),
        subtitle: AppStrings.t('my_garden_sub'),
        icon: Icons.opacity,
        color: Colors.teal,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const MyGardenScreen()),
        ),
      ),
      _ToolTileData(
        title: AppStrings.t('light_meter'),
        subtitle: AppStrings.t('light_meter_sub'),
        icon: Icons.wb_sunny,
        color: Colors.amber.shade700,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const LightMeterScreen()),
        ),
      ),
      _ToolTileData(
        title: AppStrings.t('daily_quiz'),
        subtitle: AppStrings.t('daily_quiz_sub'),
        icon: Icons.quiz,
        color: Colors.purple,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const DailyQuizScreen()),
        ),
      ),
      _ToolTileData(
        title: AppStrings.t('ask_ai_title'),
        subtitle: AppStrings.t('ask_ai_sub'),
        icon: Icons.question_answer_outlined,
        color: const Color(0xFF1B5E20),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AskBotanaScreen()),
        ),
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.t('tools_hub_title')),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: AppStrings.t('settings'),
            onPressed: () => showSettingsSheet(context),
          ),
        ],
      ),
      body: ListView.builder(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
        itemCount: tools.length,
        itemBuilder: (context, idx) {
          final t = tools[idx];
          return Card(
            elevation: 1,
            margin: const EdgeInsets.only(bottom: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(15),
            ),
            child: ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              leading: CircleAvatar(
                radius: 24,
                backgroundColor: t.color.withAlpha(isDark ? 65 : 32),
                child: Icon(t.icon, color: t.color, size: 24),
              ),
              title: Text(
                t.title,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15.5,
                ),
              ),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(t.subtitle, style: const TextStyle(fontSize: 12.5)),
              ),
              trailing: const Icon(Icons.arrow_forward_ios, size: 16),
              onTap: t.onTap,
            ),
          );
        },
      ),
    );
  }
}

class _ToolTileData {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  const _ToolTileData({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
  });
}

// 1. HEALTH GOAL FINDER
class HealthGoalScreen extends StatefulWidget {
  const HealthGoalScreen({super.key});

  @override
  State<HealthGoalScreen> createState() => _HealthGoalScreenState();
}

class _HealthGoalScreenState extends State<HealthGoalScreen> {
  HealthGoal _selected = HealthGoalEngine.goals.first;

  @override
  void initState() {
    super.initState();
    OfflineTreeDatabase.ensureLoaded().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final best = HealthGoalEngine.getBestItems(_selected);
    final cautions = HealthGoalEngine.getCautionItems(_selected);

    return Scaffold(
      appBar: AppBar(title: Text(AppStrings.t('health_goals'))),
      body: Column(
        children: [
          SizedBox(
            height: 50,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
              children: HealthGoalEngine.goals.map((g) {
                final sel = g.id == _selected.id;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(g.title),
                    selected: sel,
                    onSelected: (_) => setState(() => _selected = g),
                  ),
                );
              }).toList(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                _selected.subtitle,
                style: TextStyle(
                  fontSize: 13,
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 32),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
                  child: Row(
                    children: [
                      const Icon(Icons.thumb_up_alt_outlined,
                          size: 18, color: Colors.green),
                      const SizedBox(width: 6),
                      Text(
                        '${AppStrings.t('best_choices')} (${best.length})',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                ),
                ...best.map((item) => _TreeCard(tree: item)),
                if (cautions.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
                    child: Row(
                      children: [
                        const Icon(Icons.warning_amber_rounded,
                            size: 19, color: Colors.deepOrange),
                        const SizedBox(width: 6),
                        Text(
                          '${AppStrings.t('avoid_caution')} (${cautions.length})',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ...cautions.map((item) => Card(
                        margin: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 5),
                        color: isDark
                            ? const Color(0xFF2B1D17)
                            : Colors.orange.shade50,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: ListTile(
                          title: Text(
                            item.title,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            item.sideEffects ?? '',
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12.5),
                          ),
                          trailing: const Icon(Icons.arrow_forward_ios, size: 15),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => TreeDetailScreen(tree: item),
                            ),
                          ),
                        ),
                      )),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// 2. SIDE-BY-SIDE COMPARE (A vs B)
class CompareItemsScreen extends StatefulWidget {
  const CompareItemsScreen({super.key});

  @override
  State<CompareItemsScreen> createState() => _CompareItemsScreenState();
}

class _CompareItemsScreenState extends State<CompareItemsScreen> {
  late TreeItem _itemA;
  late TreeItem _itemB;

  @override
  void initState() {
    super.initState();
    final items = OfflineTreeDatabase.curatedItems;
    _itemA = OfflineTreeDatabase.findExact('Guava (Amrood)') ?? items.first;
    _itemB = OfflineTreeDatabase.findExact('Orange') ??
        (items.length > 1 ? items[1] : items.first);
    OfflineTreeDatabase.ensureLoaded().then((_) {
      if (!mounted) return;
      setState(() {
        _itemA = OfflineTreeDatabase.findExact(_itemA.title) ?? _itemA;
        _itemB = OfflineTreeDatabase.findExact(_itemB.title) ?? _itemB;
      });
    });
  }

  Future<void> _pickItem(bool isFirst) async {
    final all = OfflineTreeDatabase.curatedItems;
    String query = '';
    final chosen = await showModalBottomSheet<TreeItem>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final filtered = query.trim().isEmpty
                ? all
                : all
                    .where((e) =>
                        e.title.toLowerCase().contains(query.toLowerCase()) ||
                        e.scientificName
                            .toLowerCase()
                            .contains(query.toLowerCase()))
                    .toList();
            return SafeArea(
              child: SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.75,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: TextField(
                        decoration: InputDecoration(
                          hintText: AppStrings.t('search_offline_hint'),
                          prefixIcon: const Icon(Icons.search),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onChanged: (v) => setModalState(() => query = v),
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (_, idx) {
                          final it = filtered[idx];
                          return ListTile(
                            title: Text(it.title,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600)),
                            subtitle: Text(
                                '${it.category.toUpperCase()} • ${it.scientificName}'),
                            onTap: () => Navigator.pop(ctx, it),
                          );
                        },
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

    if (chosen != null && mounted) {
      setState(() {
        if (isFirst) {
          _itemA = chosen;
        } else {
          _itemB = chosen;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final careA = BotanaCareHelper.getCareAndSafety(_itemA);
    final careB = BotanaCareHelper.getCareAndSafety(_itemB);

    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.t('compare_title')),
        actions: [
          IconButton(
            icon: const Icon(Icons.compare_arrows),
            tooltip: 'Swap',
            onPressed: () => setState(() {
              final tmp = _itemA;
              _itemA = _itemB;
              _itemB = tmp;
            }),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Row(
            children: [
              Expanded(
                child: ElevatedButton(
                  onPressed: () => _pickItem(true),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1B5E20),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    _itemA.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Text('VS',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              ),
              Expanded(
                child: ElevatedButton(
                  onPressed: () => _pickItem(false),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.teal.shade700,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    _itemB.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _compareRow('Scientific Name', _itemA.scientificName, _itemB.scientificName),
          _compareRow('Category', _itemA.category.toUpperCase(), _itemB.category.toUpperCase()),
          _compareRow(
            AppStrings.t('nutrition_title'),
            _itemA.nutrition ?? 'Natural plant nutrients',
            _itemB.nutrition ?? 'Natural plant nutrients',
          ),
          _compareRow(
            AppStrings.t('benefits_title'),
            OfflineTreeDatabase.defaultBenefitsFor(_itemA),
            OfflineTreeDatabase.defaultBenefitsFor(_itemB),
          ),
          _compareRow(
            AppStrings.t('side_effects_title'),
            OfflineTreeDatabase.defaultSideEffectsFor(_itemA),
            OfflineTreeDatabase.defaultSideEffectsFor(_itemB),
          ),
          _compareRow(
            AppStrings.t('pet_child_safety'),
            '${careA.safetyLevel}\n${careA.safetyNote}',
            '${careB.safetyLevel}\n${careB.safetyNote}',
          ),
          _compareRow(
            AppStrings.t('region'),
            _itemA.region ?? 'Global',
            _itemB.region ?? 'Global',
          ),
        ],
      ),
    );
  }

  Widget _compareRow(String label, String valA, String valB) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13.5,
                color: isDark ? Colors.green.shade300 : const Color(0xFF1B5E20),
              ),
            ),
            const Divider(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(valA, style: const TextStyle(fontSize: 13, height: 1.45)),
                ),
                Container(
                  width: 1,
                  height: 48,
                  margin: const EdgeInsets.symmetric(horizontal: 10),
                  color: isDark ? Colors.white12 : Colors.black12,
                ),
                Expanded(
                  child: Text(valB, style: const TextStyle(fontSize: 13, height: 1.45)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// 3. INDIAN SEASONAL GUIDE
class SeasonalGuideScreen extends StatefulWidget {
  const SeasonalGuideScreen({super.key});

  @override
  State<SeasonalGuideScreen> createState() => _SeasonalGuideScreenState();
}

class _SeasonalGuideScreenState extends State<SeasonalGuideScreen> {
  String _season = SeasonalGuideEngine.currentIndianSeason();

  @override
  void initState() {
    super.initState();
    OfflineTreeDatabase.ensureLoaded().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final items = SeasonalGuideEngine.getItemsForSeason(_season);

    return Scaffold(
      appBar: AppBar(title: Text(AppStrings.t('seasonal_title'))),
      body: Column(
        children: [
          SizedBox(
            height: 50,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
              children: [
                _seasonChip('summer', AppStrings.t('season_summer')),
                _seasonChip('monsoon', AppStrings.t('season_monsoon')),
                _seasonChip('winter', AppStrings.t('season_winter')),
                _seasonChip('all', AppStrings.t('season_all')),
              ],
            ),
          ),
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(12, 8, 12, 6),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF17271A) : Colors.green.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isDark ? Colors.green.shade800 : Colors.green.shade200,
              ),
            ),
            child: Text(
              SeasonalGuideEngine.seasonTip(_season),
              style: const TextStyle(fontSize: 13, height: 1.45),
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.only(bottom: 24),
              itemCount: items.length,
              itemBuilder: (_, idx) => _TreeCard(tree: items[idx]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _seasonChip(String key, String label) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: _season == key,
        onSelected: (_) => setState(() => _season = key),
      ),
    );
  }
}

// 4. MY GARDEN & WATERING TRACKER (OFFLINE)
class MyGardenScreen extends StatefulWidget {
  const MyGardenScreen({super.key});

  @override
  State<MyGardenScreen> createState() => _MyGardenScreenState();
}

class _MyGardenScreenState extends State<MyGardenScreen> {
  List<GardenPlant> _plants = [];

  static const List<Map<String, dynamic>> _presets = [
    {'name': 'Tulsi (Holy Basil)', 'species': 'Ocimum tenuiflorum', 'water': 1, 'fert': 21},
    {'name': 'Rose (Gulab)', 'species': 'Rosa indica', 'water': 2, 'fert': 15},
    {'name': 'Money Plant', 'species': 'Epipremnum aureum', 'water': 4, 'fert': 30},
    {'name': 'Aloe Vera', 'species': 'Aloe barbadensis', 'water': 7, 'fert': 45},
    {'name': 'Curry Leaf (Kadi Patta)', 'species': 'Murraya koenigii', 'water': 2, 'fert': 21},
    {'name': 'Lemon Plant (Nimbu)', 'species': 'Citrus limon', 'water': 2, 'fert': 20},
    {'name': 'Tomato Pot', 'species': 'Solanum lycopersicum', 'water': 1, 'fert': 14},
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await MyGardenStorage.getPlants();
    if (mounted) setState(() => _plants = list);
  }

  Future<void> _showAddPlantDialog() async {
    final nameCtrl = TextEditingController();
    final speciesCtrl = TextEditingController();
    int waterDays = 2;
    int fertDays = 21;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      AppStrings.t('add_plant'),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _presets.map((p) {
                        return ActionChip(
                          label: Text(p['name'] as String,
                              style: const TextStyle(fontSize: 12)),
                          onPressed: () {
                            setModalState(() {
                              nameCtrl.text = p['name'] as String;
                              speciesCtrl.text = p['species'] as String;
                              waterDays = p['water'] as int;
                              fertDays = p['fert'] as int;
                            });
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Plant Name (e.g. Balcony Tulsi)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: speciesCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Species / Variety (Optional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            value: waterDays,
                            decoration: const InputDecoration(
                              labelText: 'Water Every',
                              border: OutlineInputBorder(),
                            ),
                            items: const [1, 2, 3, 4, 5, 7, 10, 14]
                                .map((d) => DropdownMenuItem(
                                      value: d,
                                      child: Text('$d day${d > 1 ? 's' : ''}'),
                                    ))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setModalState(() => waterDays = v);
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            value: fertDays,
                            decoration: const InputDecoration(
                              labelText: 'Compost / Neem',
                              border: OutlineInputBorder(),
                            ),
                            items: const [7, 14, 15, 20, 21, 30, 45]
                                .map((d) => DropdownMenuItem(
                                      value: d,
                                      child: Text('$d days'),
                                    ))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setModalState(() => fertDays = v);
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    ElevatedButton.icon(
                      onPressed: () async {
                        final nm = nameCtrl.text.trim();
                        if (nm.isEmpty) return;
                        final nowIso = DateTime.now().toIso8601String();
                        await MyGardenStorage.addPlant(
                          GardenPlant(
                            id: DateTime.now().microsecondsSinceEpoch.toString(),
                            name: nm,
                            species: speciesCtrl.text.trim(),
                            waterEveryDays: waterDays,
                            fertilizeEveryDays: fertDays,
                            lastWateredIso: nowIso,
                            lastFertilizedIso: nowIso,
                          ),
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        await _load();
                      },
                      icon: const Icon(Icons.add),
                      label: Text(AppStrings.t('add_plant')),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1B5E20),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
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
    nameCtrl.dispose();
    speciesCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(title: Text(AppStrings.t('my_garden'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddPlantDialog,
        backgroundColor: const Color(0xFF1B5E20),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: Text(AppStrings.t('add_plant')),
      ),
      body: _plants.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.opacity,
                        size: 64,
                        color: isDark ? Colors.white38 : Colors.green.shade300),
                    const SizedBox(height: 12),
                    const Text(
                      'Add your home plants (Tulsi, Rose, Money Plant, Lemon, Tomato) to track watering & compost schedules offline.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 15),
                    ),
                  ],
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 86),
              itemCount: _plants.length,
              itemBuilder: (_, idx) {
                final p = _plants[idx];
                final dueWater = p.daysUntilWater;
                final dueFert = p.daysUntilFertilize;
                final isOverdue = dueWater < 0;
                final isToday = dueWater == 0;
                final statusColor = isOverdue
                    ? Colors.redAccent
                    : isToday
                        ? Colors.orange
                        : Colors.green;
                final waterLabel = isOverdue
                    ? '${AppStrings.t('overdue_days')} (${dueWater.abs()}d)'
                    : isToday
                        ? AppStrings.t('water_due')
                        : 'Water in ${dueWater}d';

                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    p.name,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  if (p.species.isNotEmpty)
                                    Text(
                                      p.species,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontStyle: FontStyle.italic,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 9, vertical: 4),
                              decoration: BoxDecoration(
                                color: statusColor.withAlpha(38),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: statusColor),
                              ),
                              child: Text(
                                waterLabel,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.bold,
                                  color: statusColor,
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline, size: 20),
                              onPressed: () async {
                                await MyGardenStorage.removePlant(p.id);
                                await _load();
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Schedule: Water every ${p.waterEveryDays}d • Compost/Neem in ${dueFert <= 0 ? 'Due now!' : '${dueFert}d'}',
                          style: const TextStyle(fontSize: 12.5),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: () async {
                                  await MyGardenStorage.markWatered(p.id);
                                  await _load();
                                },
                                icon: const Icon(Icons.opacity, size: 17),
                                label: Text(AppStrings.t('watered_today')),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF1B5E20),
                                  foregroundColor: Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () async {
                                  await MyGardenStorage.markFertilized(p.id);
                                  await _load();
                                },
                                icon: const Icon(Icons.spa, size: 17),
                                label: const Text('Compost / Neem'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

// 5. CAMERA SUNLIGHT METER (100% OFFLINE USING CAMERA LUMINANCE)
class LightMeterScreen extends StatefulWidget {
  const LightMeterScreen({super.key});

  @override
  State<LightMeterScreen> createState() => _LightMeterScreenState();
}

class _LightMeterScreenState extends State<LightMeterScreen>
    with WidgetsBindingObserver {
  CameraController? _controller;
  bool _ready = false;
  bool _disposed = false;
  double _brightness = 0.0; // 0-255
  DateTime _lastSample = DateTime.fromMillisecondsSinceEpoch(0);
  String _error = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCam();
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _stopAndDispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final c = _controller;
    if (state == AppLifecycleState.inactive) {
      _stopAndDispose();
      if (mounted) setState(() => _ready = false);
    } else if (state == AppLifecycleState.resumed && c == null && !_disposed) {
      _initCam();
    }
  }

  Future<void> _stopAndDispose() async {
    final c = _controller;
    _controller = null;
    if (c != null) {
      if (c.value.isInitialized && c.value.isStreamingImages) {
        try {
          await c.stopImageStream();
        } catch (_) {}
      }
      try {
        await c.dispose();
      } catch (_) {}
    }
  }

  Future<void> _initCam() async {
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) {
        if (mounted) setState(() => _error = 'No camera detected.');
        return;
      }
      final back = cams.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cams.first,
      );
      final c = CameraController(
        back,
        ResolutionPreset.low,
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid
            ? ImageFormatGroup.yuv420
            : ImageFormatGroup.bgra8888,
      );
      await c.initialize();
      if (!mounted || _disposed) {
        await c.dispose();
        return;
      }
      _controller = c;
      setState(() {
        _ready = true;
        _error = '';
      });
      await c.startImageStream(_onFrame);
    } catch (e) {
      if (mounted) setState(() => _error = 'Camera unavailable: $e');
    }
  }

  void _onFrame(CameraImage image) {
    if (_disposed || !mounted) return;
    final now = DateTime.now();
    if (now.difference(_lastSample).inMilliseconds < 350) return;
    _lastSample = now;

    if (image.planes.isEmpty) return;
    final bytes = image.planes[0].bytes;
    if (bytes.isEmpty) return;

    final isBgra = image.planes.length == 1 &&
        image.format.group == ImageFormatGroup.bgra8888;

    double sum = 0;
    int count = 0;
    if (isBgra && bytes.length >= 4) {
      final pixelCount = bytes.length ~/ 4;
      final pixelStep = (pixelCount ~/ 400).clamp(1, 500);
      for (int p = 0; p < pixelCount; p += pixelStep) {
        final idx = p * 4;
        if (idx + 2 < bytes.length) {
          final b = bytes[idx];
          final g = bytes[idx + 1];
          final r = bytes[idx + 2];
          sum += (0.299 * r + 0.587 * g + 0.114 * b);
          count++;
        }
      }
    } else {
      final step = (bytes.length ~/ 400).clamp(1, 500);
      for (int i = 0; i < bytes.length; i += step) {
        sum += bytes[i];
        count++;
      }
    }
    if (count > 0 && mounted && !_disposed) {
      setState(() => _brightness = sum / count);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pct = (_brightness / 255.0).clamp(0.0, 1.0);
    final approxLux = (pct * pct * 25000).round();

    String zoneTitle;
    String zoneTip;
    Color zoneColor;
    if (pct < 0.28) {
      zoneTitle = 'Low Light (Shade)';
      zoneTip = 'Best for: Snake Plant, ZZ Plant, Money Plant (Pothos), Peace Lily.';
      zoneColor = Colors.blueGrey;
    } else if (pct < 0.55) {
      zoneTitle = 'Medium / Indirect Light';
      zoneTip = 'Best for: Areca Palm, Money Plant, Fern, Mint (Pudina), Coriander.';
      zoneColor = Colors.teal;
    } else if (pct < 0.78) {
      zoneTitle = 'Bright Indirect Sunlight';
      zoneTip = 'Best for: Aloe Vera, Jade Plant, Spinach, Curry Leaf, Peace Lily.';
      zoneColor = Colors.green;
    } else {
      zoneTitle = 'Direct Bright Sunlight';
      zoneTip = 'Best for: Tulsi, Rose, Tomato, Chilli, Lemon, Hibiscus, Bougainvillea.';
      zoneColor = Colors.orange;
    }

    return Scaffold(
      appBar: AppBar(title: Text(AppStrings.t('light_meter'))),
      body: Column(
        children: [
          Expanded(
            child: _error.isNotEmpty
                ? Center(child: Text(_error))
                : (_ready && _controller != null)
                    ? SizedBox.expand(
                        child: FittedBox(
                          fit: BoxFit.cover,
                          child: SizedBox(
                            width: _controller!.value.previewSize?.height ?? 360,
                            height: _controller!.value.previewSize?.width ?? 640,
                            child: CameraPreview(_controller!),
                          ),
                        ),
                      )
                    : const Center(child: CircularProgressIndicator()),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            color: Theme.of(context).scaffoldBackgroundColor,
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.wb_sunny, color: zoneColor, size: 28),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          zoneTitle,
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                            color: zoneColor,
                          ),
                        ),
                      ),
                      Text(
                        '~$approxLux lux',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  LinearProgressIndicator(
                    value: pct,
                    minHeight: 10,
                    color: zoneColor,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  const SizedBox(height: 10),
                  Text(zoneTip, style: const TextStyle(fontSize: 13.5, height: 1.45)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// 6. DAILY PLANT & NUTRITION QUIZ (5 MCQs + SCORE + STREAK)
class DailyQuizScreen extends StatefulWidget {
  const DailyQuizScreen({super.key});

  @override
  State<DailyQuizScreen> createState() => _DailyQuizScreenState();
}

class _DailyQuizScreenState extends State<DailyQuizScreen> {
  List<QuizQuestion> _questions = [];
  int _index = 0;
  int _score = 0;
  int? _selectedOption;
  bool _finished = false;
  int _seedOffset = 0;
  int _streak = 0;
  int _best = 0;

  @override
  void initState() {
    super.initState();
    _startQuiz();
  }

  Future<void> _startQuiz() async {
    await OfflineTreeDatabase.ensureLoaded();
    final stats = await DailyQuizEngine.loadStats();
    final qs = DailyQuizEngine.generateQuestions(seedOffset: _seedOffset);
    if (!mounted) return;
    setState(() {
      _streak = stats['streak'] ?? 0;
      _best = stats['best'] ?? 0;
      _questions = qs;
      _index = 0;
      _score = 0;
      _selectedOption = null;
      _finished = false;
    });
  }

  void _chooseOption(int optIdx) {
    if (_selectedOption != null) return;
    final q = _questions[_index];
    setState(() {
      _selectedOption = optIdx;
      if (optIdx == q.correctIndex) _score++;
    });
  }

  Future<void> _next() async {
    if (_index + 1 < _questions.length) {
      setState(() {
        _index++;
        _selectedOption = null;
      });
    } else {
      final updated = await DailyQuizEngine.recordResult(_score);
      if (!mounted) return;
      setState(() {
        _finished = true;
        _streak = updated['streak'] ?? _streak;
        _best = updated['best'] ?? _best;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(title: Text(AppStrings.t('daily_quiz'))),
      body: _questions.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : _finished
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.stars, size: 72, color: Colors.amber),
                        const SizedBox(height: 12),
                        Text(
                          'Score: $_score / ${_questions.length}',
                          style: const TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${AppStrings.t('quiz_streak')}: $_streak day(s)  •  ${AppStrings.t('quiz_best')}: $_best/${_questions.length}',
                          style: const TextStyle(fontSize: 15),
                        ),
                        const SizedBox(height: 20),
                        ElevatedButton.icon(
                          onPressed: () {
                            _seedOffset++;
                            _startQuiz();
                          },
                          icon: const Icon(Icons.refresh),
                          label: Text(AppStrings.t('quiz_restart')),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF1B5E20),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 24, vertical: 13),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Chip(
                            avatar: const Icon(Icons.whatshot,
                                size: 16, color: Colors.deepOrange),
                            label: Text('${AppStrings.t('quiz_streak')}: $_streak'),
                          ),
                          const SizedBox(width: 8),
                          Chip(
                            avatar: const Icon(Icons.stars,
                                size: 16, color: Colors.amber),
                            label: Text('${AppStrings.t('quiz_best')}: $_best/${_questions.length}'),
                          ),
                          const Spacer(),
                          Text(
                            'Q ${_index + 1}/${_questions.length}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Card(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            _questions[_index].prompt,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              height: 1.45,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      ...List.generate(_questions[_index].options.length, (i) {
                        final q = _questions[_index];
                        final answered = _selectedOption != null;
                        final isCorrect = i == q.correctIndex;
                        final isPicked = i == _selectedOption;
                        Color? bg;
                        if (answered && isCorrect) {
                          bg = Colors.green.withAlpha(isDark ? 90 : 50);
                        } else if (answered && isPicked && !isCorrect) {
                          bg = Colors.redAccent.withAlpha(isDark ? 90 : 50);
                        }
                        return Card(
                          color: bg,
                          margin: const EdgeInsets.only(bottom: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: ListTile(
                            title: Text(q.options[i],
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600)),
                            trailing: answered
                                ? Icon(
                                    isCorrect
                                        ? Icons.check_circle
                                        : isPicked
                                            ? Icons.close
                                            : null,
                                    color: isCorrect
                                        ? Colors.green
                                        : Colors.redAccent,
                                  )
                                : null,
                            onTap: () => _chooseOption(i),
                          ),
                        );
                      }),
                      if (_selectedOption != null) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF17271A)
                                : Colors.green.shade50,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            _questions[_index].explanation,
                            style: const TextStyle(fontSize: 13.5, height: 1.45),
                          ),
                        ),
                        const SizedBox(height: 14),
                        ElevatedButton(
                          onPressed: _next,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF1B5E20),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                          ),
                          child: Text(AppStrings.t('quiz_next')),
                        ),
                      ],
                    ],
                  ),
                ),
    );
  }
}

// 7. ASK BOTANA AI (Q&A WITH OFFLINE FALLBACK + WORKER SUPPORT)
class AskBotanaScreen extends StatefulWidget {
  final TreeItem? contextItem;
  const AskBotanaScreen({super.key, this.contextItem});

  @override
  State<AskBotanaScreen> createState() => _AskBotanaScreenState();
}

class _AskBotanaScreenState extends State<AskBotanaScreen> {
  final TextEditingController _ctrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  final List<Map<String, String>> _messages = [];
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    OfflineTreeDatabase.ensureLoaded();
    final subject = widget.contextItem?.title;
    _messages.add({
      'role': 'bot',
      'text': subject != null
          ? 'Ask anything about $subject — benefits, side effects, diabetes/BP safety, or growing care!'
          : 'Ask Botana anything about trees, fruits, vegetables, fayde/nuksan, or plant diseases (works offline too!).',
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _ask(String raw) async {
    final q = raw.trim();
    if (q.isEmpty || _sending) return;
    _ctrl.clear();
    setState(() {
      _messages.add({'role': 'user', 'text': q});
      _sending = true;
    });
    _scrollToBottom();

    String? onlineAnswer;
    try {
      final resp = await http
          .post(
            Uri.https(kScannerWorkerHost, '/'),
            headers: const {'Content-Type': 'application/json'},
            body: json.encode({
              'mode': 'qa',
              'question': q,
              'subject': widget.contextItem?.title ?? '',
              'language': AppStrings.current.englishName,
            }),
          )
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode == 200) {
        final decoded = json.decode(resp.body);
        if (decoded is Map &&
            decoded['answer'] != null &&
            decoded['answer'].toString().trim().isNotEmpty) {
          onlineAnswer = decoded['answer'].toString().trim();
        }
      }
    } catch (_) {}

    final finalReply = onlineAnswer ??
        BotanaQaEngine.buildOfflineAnswer(q, contextItem: widget.contextItem);

    if (!mounted) return;
    setState(() {
      _sending = false;
      _messages.add({'role': 'bot', 'text': finalReply});
    });
    _scrollToBottom();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final subject = widget.contextItem?.title;
    final suggestions = subject != null
        ? [
            'Is $subject safe for diabetes?',
            'What are side effects of $subject?',
            'How to care for $subject plant?',
            'Key nutrients in $subject?',
          ]
        : [
            'Best fruits for diabetes?',
            'Best vegetables for weight loss?',
            'Foods for haemoglobin & iron?',
            'Why are plant leaves turning yellow?',
          ];

    return Scaffold(
      appBar: AppBar(
        title: Text(subject != null
            ? '${AppStrings.t('ask_ai_title')} • $subject'
            : AppStrings.t('ask_ai_title')),
      ),
      body: Column(
        children: [
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
              children: suggestions
                  .map((s) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ActionChip(
                          label: Text(s, style: const TextStyle(fontSize: 12)),
                          onPressed: () => _ask(s),
                        ),
                      ))
                  .toList(),
            ),
          ),
          Expanded(
            child: ListView.builder(
              controller: _scrollCtrl,
              padding: const EdgeInsets.all(14),
              itemCount: _messages.length,
              itemBuilder: (_, idx) {
                final msg = _messages[idx];
                final isUser = msg['role'] == 'user';
                return Align(
                  alignment:
                      isUser ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 320),
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isUser
                          ? const Color(0xFF1B5E20)
                          : (isDark
                              ? const Color(0xFF1C271E)
                              : Colors.white),
                      borderRadius: BorderRadius.circular(14),
                      border: isUser
                          ? null
                          : Border.all(
                              color: isDark
                                  ? Colors.white12
                                  : Colors.green.shade100,
                            ),
                    ),
                    child: Text(
                      msg['text'] ?? '',
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.45,
                        color: isUser ? Colors.white : null,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          if (_sending)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: LinearProgressIndicator(minHeight: 3),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      textInputAction: TextInputAction.send,
                      decoration: InputDecoration(
                        hintText: AppStrings.t('ask_ai_hint'),
                        filled: true,
                        fillColor:
                            isDark ? const Color(0xFF1B241D) : Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onSubmitted: _ask,
                    ),
                  ),
                  const SizedBox(width: 8),
                  CircleAvatar(
                    backgroundColor: const Color(0xFF1B5E20),
                    child: IconButton(
                      icon: const Icon(Icons.send, color: Colors.white),
                      onPressed: () => _ask(_ctrl.text),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
