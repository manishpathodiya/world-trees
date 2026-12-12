import 'dart:convert';
import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'tree_core.dart';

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
      final top = featured.take(18).toList();
      final titles = top.map((t) => t.scientificName).join('|');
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

      if (!mounted || !_showingFeatured) return;
      setState(() {
        _trees = featured.map((item) {
          final key = item.scientificName.toLowerCase();
          final target = redirectMap[key] ?? key;
          final thumb = titleToThumb[target] ?? titleToThumb[key];
          if (thumb == null) return item;
          return item.copyWith(imageUrl: thumb);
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
              : 'World tree encyclopedia entry';
      final thumb = p['thumbnail']?['source']?.toString();

      results.add(TreeItem(
        title: title,
        scientificName: title,
        subtitle: subtitle,
        imageUrl: thumb,
        assetImage: OfflineTreeDatabase.findAssetImage(title),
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
            offlineSummary: offlineRec?.offlineSummary,
            assetImage: offlineRec?.assetImage ??
                OfflineTreeDatabase.findAssetImage(canonical),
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
          child: _buildCardImage(),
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

  Widget _buildCardImage() {
    Widget offlineImg() {
      if (tree.assetImage != null) {
        return Image.asset(
          tree.assetImage!,
          width: 60,
          height: 60,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _localOrPlaceholder(),
        );
      }
      return _localOrPlaceholder();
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

  Widget _localOrPlaceholder() {
    if (tree.localImagePath != null && File(tree.localImagePath!).existsSync()) {
      return Image.file(
        File(tree.localImagePath!),
        width: 60,
        height: 60,
        fit: BoxFit.cover,
      );
    }
    return _placeholder();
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
  String? _assetImage;
  String? _localImagePath;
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
    _assetImage = widget.tree.assetImage ??
        localMatch?.assetImage ??
        OfflineTreeDatabase.findAssetImage(_scientificName) ??
        OfflineTreeDatabase.findAssetImage(_displayTitle);
    _localImagePath = widget.tree.localImagePath;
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
    return Scaffold(
      appBar: AppBar(
        title: Text(_displayTitle),
        backgroundColor: const Color(0xFF1B5E20),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.language),
            onPressed: () => showLanguagePickerSheet(context),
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
              child: _buildHeroImage(),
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

  Widget _buildHeroImage() {
    Widget offlineHero() {
      if (_assetImage != null) {
        return Image.asset(
          _assetImage!,
          height: 240,
          width: double.infinity,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _localOrPlaceholder(),
        );
      }
      return _localOrPlaceholder();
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

  Widget _localOrPlaceholder() {
    if (_localImagePath != null && File(_localImagePath!).existsSync()) {
      return Image.file(
        File(_localImagePath!),
        height: 240,
        width: double.infinity,
        fit: BoxFit.cover,
      );
    }
    return _heroPlaceholder();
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
  int _emptyFrameCount = 0;
  String? _lastScannedImagePath;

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
      OfflineTreeDatabase.ensureLoaded(),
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
      _lastScannedImagePath = file.path;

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
    _lastScannedImagePath = file.path;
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
        out.add(ScanPrediction(
          commonName: common.isNotEmpty ? common : sci,
          scientificName: sci.isNotEmpty ? sci : common,
          confidence: asInt(item['confidence'], 80).toDouble(),
          source: 'Gemini AI',
          family: item['family']?.toString(),
          genus: item['genus']?.toString(),
          order: item['order']?.toString(),
          shortInfo: item['shortInfo']?.toString(),
          assetImage: OfflineTreeDatabase.findAssetImage(sci) ??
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
        bundledAsset == null &&
        _cameraController != null &&
        _cameraController!.value.isInitialized) {
      try {
        final snap = await _cameraController!.takePicture();
        photoPath = snap.path;
      } catch (_) {}
    }

    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TreeDetailScreen(
          tree: TreeItem(
            title: pred.commonName,
            scientificName: pred.scientificName,
            subtitle: pred.shortInfo ?? '',
            assetImage: bundledAsset,
            localImagePath: photoPath,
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
