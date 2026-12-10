import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:image_picker/image_picker.dart';

const Map<String, String> _wikiHeaders = {
  'User-Agent':
      'WorldTreesApp/1.1 (https://github.com/manishpathodiya/world-trees)',
  'Accept': 'application/json',
};

const String _gbifBackboneKey = 'd7dddbf4-2cf0-4f39-9b2a-bb099caae36c';
const Duration _apiTimeout = Duration(seconds: 15);

int _asInt(dynamic value, [int fallback = 9999]) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

void main() {
  runApp(const WorldTreesApp());
}

class WorldTreesApp extends StatelessWidget {
  const WorldTreesApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'World Trees',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1B5E20),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF4F7F3),
      ),
      home: const TreeHomeScreen(),
    );
  }
}

class TreeItem {
  final String title;
  final String scientificName;
  final String subtitle;
  final String? region;
  final String? imageUrl;
  final String? family;
  final String? genus;
  final String? order;

  const TreeItem({
    required this.title,
    required this.scientificName,
    required this.subtitle,
    this.region,
    this.imageUrl,
    this.family,
    this.genus,
    this.order,
  });
}

const List<TreeItem> _featuredTrees = [
  TreeItem(
    title: 'Neem',
    scientificName: 'Azadirachta indica',
    subtitle: 'Fast-growing evergreen tree prized for medicinal leaves and oil',
    region: 'Indian Subcontinent',
    family: 'Meliaceae',
    genus: 'Azadirachta',
    order: 'Sapindales',
  ),
  TreeItem(
    title: 'Banyan',
    scientificName: 'Ficus benghalensis',
    subtitle: 'National tree of India known for spreading aerial prop roots',
    region: 'South Asia',
    family: 'Moraceae',
    genus: 'Ficus',
    order: 'Rosales',
  ),
  TreeItem(
    title: 'Sacred Fig (Peepal)',
    scientificName: 'Ficus religiosa',
    subtitle: 'Long-lived fig tree with distinctive heart-shaped leaves',
    region: 'South & Southeast Asia',
    family: 'Moraceae',
    genus: 'Ficus',
    order: 'Rosales',
  ),
  TreeItem(
    title: 'Mango',
    scientificName: 'Mangifera indica',
    subtitle: 'Large evergreen tropical fruit tree cultivated worldwide',
    region: 'South Asia',
    family: 'Anacardiaceae',
    genus: 'Mangifera',
    order: 'Sapindales',
  ),
  TreeItem(
    title: 'Teak',
    scientificName: 'Tectona grandis',
    subtitle: 'Tropical hardwood tree valued for weather-resistant timber',
    region: 'South & Southeast Asia',
    family: 'Lamiaceae',
    genus: 'Tectona',
    order: 'Lamiales',
  ),
  TreeItem(
    title: 'Indian Sandalwood',
    scientificName: 'Santalum album',
    subtitle: 'Small tropical tree famous for fragrant heartwood and oil',
    region: 'Southern India & Indonesia',
    family: 'Santalaceae',
    genus: 'Santalum',
    order: 'Santalales',
  ),
  TreeItem(
    title: 'Giant Sequoia',
    scientificName: 'Sequoiadendron giganteum',
    subtitle: 'World\'s largest single-stem tree by volume, living 3,000+ years',
    region: 'California, USA',
    family: 'Cupressaceae',
    genus: 'Sequoiadendron',
    order: 'Pinales',
  ),
  TreeItem(
    title: 'African Baobab',
    scientificName: 'Adansonia digitata',
    subtitle: 'Iconic water-storing tree with a massive bottle-shaped trunk',
    region: 'Sub-Saharan Africa',
    family: 'Malvaceae',
    genus: 'Adansonia',
    order: 'Malvales',
  ),
  TreeItem(
    title: 'English Oak',
    scientificName: 'Quercus robur',
    subtitle: 'Sturdy deciduous oak supporting hundreds of woodland species',
    region: 'Europe & Western Asia',
    family: 'Fagaceae',
    genus: 'Quercus',
    order: 'Fagales',
  ),
  TreeItem(
    title: 'Japanese Maple',
    scientificName: 'Acer palmatum',
    subtitle: 'Graceful ornamental tree celebrated for crimson autumn leaves',
    region: 'Japan, Korea & China',
    family: 'Sapindaceae',
    genus: 'Acer',
    order: 'Sapindales',
  ),
  TreeItem(
    title: 'Cherry Blossom (Sakura)',
    scientificName: 'Prunus serrulata',
    subtitle: 'Ornamental flowering cherry famous for spring pink blooms',
    region: 'East Asia',
    family: 'Rosaceae',
    genus: 'Prunus',
    order: 'Rosales',
  ),
  TreeItem(
    title: 'Coconut Palm',
    scientificName: 'Cocos nucifera',
    subtitle: 'Coastal tropical palm providing food, water, oil, and fibre',
    region: 'Tropical Coastlines',
    family: 'Arecaceae',
    genus: 'Cocos',
    order: 'Arecales',
  ),
  TreeItem(
    title: 'Kapok Tree',
    scientificName: 'Ceiba pentandra',
    subtitle: 'Towering rainforest emergent tree with giant buttress roots',
    region: 'Central & South America',
    family: 'Malvaceae',
    genus: 'Ceiba',
    order: 'Malvales',
  ),
  TreeItem(
    title: 'Scots Pine',
    scientificName: 'Pinus sylvestris',
    subtitle: 'Widely distributed evergreen conifer with reddish upper bark',
    region: 'Europe & Northern Asia',
    family: 'Pinaceae',
    genus: 'Pinus',
    order: 'Pinales',
  ),
  TreeItem(
    title: 'Weeping Willow',
    scientificName: 'Salix babylonica',
    subtitle: 'Waterside deciduous tree with long, drooping branches',
    region: 'Northern China',
    family: 'Salicaceae',
    genus: 'Salix',
    order: 'Malpighiales',
  ),
  TreeItem(
    title: 'Coast Redwood',
    scientificName: 'Sequoia sempervirens',
    subtitle: 'Tallest living tree species on Earth, reaching over 115 metres',
    region: 'Pacific Coast, USA',
    family: 'Cupressaceae',
    genus: 'Sequoia',
    order: 'Pinales',
  ),
];

class TreeHomeScreen extends StatefulWidget {
  const TreeHomeScreen({super.key});

  @override
  State<TreeHomeScreen> createState() => _TreeHomeScreenState();
}

class _TreeHomeScreenState extends State<TreeHomeScreen> {
  final TextEditingController _searchController = TextEditingController();
  List<TreeItem> _trees = [];
  bool _isLoading = false;
  String _error = '';
  bool _scientificMode = false;
  bool _showingFeatured = true;

  @override
  void initState() {
    super.initState();
    _loadFeaturedWithImages();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadFeaturedWithImages() async {
    setState(() {
      _showingFeatured = true;
      _trees = List<TreeItem>.from(_featuredTrees);
      _error = '';
      _isLoading = false;
    });

    try {
      final titles = _featuredTrees.map((t) => t.scientificName).join('|');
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
        _trees = _featuredTrees.map((item) {
          final key = item.scientificName.toLowerCase();
          final target = redirectMap[key] ?? key;
          final thumb = titleToThumb[target] ?? titleToThumb[key];
          return TreeItem(
            title: item.title,
            scientificName: item.scientificName,
            subtitle: item.subtitle,
            region: item.region,
            imageUrl: thumb,
            family: item.family,
            genus: item.genus,
            order: item.order,
          );
        }).toList();
      });
    } catch (_) {
      // Featured list remains visible with fallback icons
    }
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
      _error = '';
    });

    if (_scientificMode) {
      await _searchGbifPlants(query);
    } else {
      await _searchWikipediaTrees(query);
    }
  }

  Future<void> _searchWikipediaTrees(String query) async {
    try {
      final lower = query.toLowerCase();
      final searchTerm =
          (lower.contains('tree') || lower.contains('plant') || query.contains(' '))
              ? query
              : '$query tree';

      final url = Uri.parse(
        'https://en.wikipedia.org/w/api.php'
        '?action=query&format=json&generator=search'
        '&gsrsearch=${Uri.encodeComponent(searchTerm)}'
        '&gsrnamespace=0&gsrlimit=20'
        '&prop=pageimages|extracts|description|pageprops'
        '&piprop=thumbnail&pithumbsize=320'
        '&exintro=1&explaintext=1&exchars=200&exlimit=20',
      );

      final response =
          await http.get(url, headers: _wikiHeaders).timeout(_apiTimeout);
      if (!mounted) return;

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final pagesMap = data['query']?['pages'];
        if (pagesMap is! Map || pagesMap.isEmpty) {
          setState(() {
            _trees = [];
            _isLoading = false;
          });
          return;
        }

        final pagesList = pagesMap.values.whereType<Map>().toList()
          ..sort(
              (a, b) => _asInt(a['index']).compareTo(_asInt(b['index'])));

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
                  : 'Tap to read full tree encyclopedia entry';
          final thumb = p['thumbnail']?['source']?.toString();

          results.add(TreeItem(
            title: title,
            scientificName: title,
            subtitle: subtitle,
            imageUrl: thumb,
          ));
        }

        setState(() {
          _trees = results;
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = 'Failed to load results (HTTP ${response.statusCode}).';
          _isLoading = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Unable to connect. Please check your internet connection.';
        _isLoading = false;
      });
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

          results.add(TreeItem(
            title: commonName.isNotEmpty ? commonName : canonical,
            scientificName: canonical,
            subtitle:
                'Family: ${family ?? 'Plantae'}${order != null ? ' • Order: $order' : ''}',
            family: family,
            genus: genus,
            order: order,
          ));
        }

        setState(() {
          _trees = results;
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = 'GBIF API Error (HTTP ${response.statusCode}).';
          _isLoading = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Unable to connect. Please check your internet connection.';
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('World Trees Encyclopedia'),
        backgroundColor: const Color(0xFF1B5E20),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.camera_alt),
            tooltip: 'Scan Plant / Leaf',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const LeafScannerScreen()),
              );
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const LeafScannerScreen()),
          );
        },
        backgroundColor: const Color(0xFF1B5E20),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.document_scanner),
        label: const Text('Scan Leaf'),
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
                hintText: _scientificMode
                    ? 'Search global plant species (e.g. Ficus, Quercus)...'
                    : 'Search any tree (e.g. Neem, Baobab, Pine, Oak)...',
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
              onChanged: (_) => setState(() {}),
              onSubmitted: _searchTrees,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('Encyclopedia'),
                  selected: !_scientificMode,
                  onSelected: (selected) {
                    if (selected && _scientificMode) {
                      setState(() => _scientificMode = false);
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
                  label: const Text('Scientific Species (GBIF)'),
                  selected: _scientificMode,
                  onSelected: (selected) {
                    if (selected && !_scientificMode) {
                      setState(() => _scientificMode = true);
                      if (_searchController.text.trim().isNotEmpty) {
                        _searchTrees(_searchController.text);
                      }
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 42,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: const [
                'Neem',
                'Banyan',
                'Peepal',
                'Mango',
                'Oak',
                'Pine',
                'Maple',
                'Baobab',
                'Teak',
                'Redwood',
                'Willow',
                'Bamboo',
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
          if (_showingFeatured)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Featured World Trees',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error.isNotEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.wifi_off,
                                  size: 48, color: Colors.grey),
                              const SizedBox(height: 12),
                              Text(_error, textAlign: TextAlign.center),
                              const SizedBox(height: 12),
                              ElevatedButton(
                                onPressed: () =>
                                    _searchTrees(_searchController.text),
                                child: const Text('Retry'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : _trees.isEmpty
                        ? const Center(
                            child: Padding(
                              padding: EdgeInsets.all(20),
                              child: Text(
                                'No matching trees found.\nTry another common or scientific name.',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.only(bottom: 84, top: 4),
                            itemCount: _trees.length,
                            itemBuilder: (context, index) {
                              final tree = _trees[index];
                              return Card(
                                elevation: 1,
                                color: Colors.white,
                                margin: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 6),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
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
                                            errorBuilder: (_, __, ___) =>
                                                _treePlaceholder(60),
                                          )
                                        : _treePlaceholder(60),
                                  ),
                                  title: Text(
                                    tree.title,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold),
                                  ),
                                  subtitle: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      if (tree.scientificName != tree.title)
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
                                          'Native: ${tree.region}',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: Colors.grey.shade700,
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
                                  trailing: const Icon(Icons.arrow_forward_ios,
                                      size: 16),
                                  onTap: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            TreeDetailScreen(tree: tree),
                                      ),
                                    );
                                  },
                                ),
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }

  Widget _treePlaceholder(double size) {
    return Container(
      width: size,
      height: size,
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
  String? _fallbackNote;
  String? _imageUrl;
  String _displayTitle = '';
  String _scientificName = '';
  String _family = 'Loading...';
  String _genus = 'Loading...';
  String _order = 'Loading...';
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _displayTitle = widget.tree.title;
    _scientificName = widget.tree.scientificName;
    _imageUrl = widget.tree.imageUrl;
    _family = widget.tree.family ?? 'Loading...';
    _genus = widget.tree.genus ?? 'Loading...';
    _order = widget.tree.order ?? 'Loading...';
    _loadAllDetails();
  }

  Future<void> _loadAllDetails() async {
    await Future.wait([
      _fetchWikiDetails(),
      _fetchGbifTaxonomy(),
    ]);
    if (mounted) {
      setState(() => _isLoading = false);
    }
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

  Future<void> _fetchWikiDetails() async {
    final primaryQuery = widget.tree.scientificName.isNotEmpty
        ? widget.tree.scientificName
        : widget.tree.title;

    if (await _fetchWikiPageByTitle(primaryQuery)) return;

    final foundTitle = await _findClosestWikiTitle(primaryQuery);
    if (foundTitle != null && await _fetchWikiPageByTitle(foundTitle)) return;

    final genusName = widget.tree.genus ??
        (primaryQuery.contains(' ') ? primaryQuery.split(' ').first : '');
    if (genusName.isNotEmpty &&
        genusName.toLowerCase() != primaryQuery.toLowerCase()) {
      if (await _fetchWikiPageByTitle(genusName)) {
        if (mounted) {
          setState(() {
            _fallbackNote =
                'Exact Wikipedia article for "$primaryQuery" was not available. Showing botanical information for its genus ($genusName).';
          });
        }
        return;
      }
    }

    if (mounted) {
      setState(() {
        _sections = [
          _ArticleSection(
            body:
                'A full Wikipedia encyclopedia article for "$primaryQuery" is not yet available. You can still review its verified botanical classification above.',
          ),
        ];
      });
    }
  }

  Future<String?> _findClosestWikiTitle(String query) async {
    try {
      final searchUrl = Uri.parse(
        'https://en.wikipedia.org/w/api.php'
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

  Future<bool> _fetchWikiPageByTitle(String title) async {
    try {
      final url = Uri.parse(
        'https://en.wikipedia.org/w/api.php'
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
    if (widget.tree.family != null &&
        widget.tree.genus != null &&
        widget.tree.order != null) {
      return;
    }

    try {
      final queryName = widget.tree.scientificName.isNotEmpty
          ? widget.tree.scientificName
          : widget.tree.title;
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
            _family = data['family']?.toString() ?? 'N/A';
            _genus = data['genus']?.toString() ?? 'N/A';
            _order = data['order']?.toString() ?? 'N/A';
          });
          return;
        }
      }
    } catch (_) {}

    if (mounted) {
      setState(() {
        if (_family == 'Loading...') _family = 'N/A';
        if (_genus == 'Loading...') _genus = 'N/A';
        if (_order == 'Loading...') _order = 'N/A';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_displayTitle),
        backgroundColor: const Color(0xFF1B5E20),
        foregroundColor: Colors.white,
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
            if (widget.tree.region != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    Icon(Icons.public, size: 16, color: Colors.green.shade800),
                    const SizedBox(width: 6),
                    Text(
                      'Native Region: ${widget.tree.region}',
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey.shade800,
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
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
                    const Text(
                      'Botanical Classification',
                      style:
                          TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    _infoRow('Kingdom', 'Plantae'),
                    _infoRow('Order', _order),
                    _infoRow('Family', _family),
                    _infoRow('Genus', _genus),
                  ],
                ),
              ),
            ),
            if (_fallbackNote != null)
              Container(
                margin: const EdgeInsets.only(top: 14),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.amber.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.amber.shade200),
                ),
                child: Text(
                  _fallbackNote!,
                  style: TextStyle(fontSize: 13, color: Colors.amber.shade900),
                ),
              ),
            const SizedBox(height: 20),
            const Text(
              'About this Tree',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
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
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _heroPlaceholder() {
    return Container(
      height: 200,
      width: double.infinity,
      color: Colors.green.shade50,
      child: const Icon(Icons.park, size: 84, color: Color(0xFF1B5E20)),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: 85,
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

class LeafScannerScreen extends StatefulWidget {
  const LeafScannerScreen({super.key});

  @override
  State<LeafScannerScreen> createState() => _LeafScannerScreenState();
}

class _LeafScannerScreenState extends State<LeafScannerScreen> {
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _apiKeyController = TextEditingController();
  File? _selectedImage;
  bool _isScanning = false;
  String _selectedOrgan = 'auto';
  String _statusMessage =
      'Take a clear photo of a leaf, flower, fruit, or bark to identify the tree.';
  int? _remainingQuota;
  List<dynamic> _results = [];

  static const List<Map<String, String>> _organOptions = [
    {'id': 'auto', 'label': 'Auto'},
    {'id': 'leaf', 'label': 'Leaf'},
    {'id': 'flower', 'label': 'Flower'},
    {'id': 'fruit', 'label': 'Fruit'},
    {'id': 'bark', 'label': 'Bark'},
  ];

  @override
  void dispose() {
    _apiKeyController.dispose();
    super.dispose();
  }

  Future<void> _pickAndIdentify(ImageSource source) async {
    final apiKey = _apiKeyController.text.trim();
    if (apiKey.isEmpty) {
      setState(() {
        _statusMessage =
            'Please paste your free Pl@ntNet API key first (from my.plantnet.org).';
      });
      return;
    }

    final XFile? image = await _picker.pickImage(
      source: source,
      imageQuality: 90,
      maxWidth: 1280,
    );
    if (image == null) return;

    setState(() {
      _selectedImage = File(image.path);
      _isScanning = true;
      _statusMessage = 'Identifying plant with Pl@ntNet AI...';
      _results = [];
    });

    try {
      final uri = Uri.parse(
        'https://my-api.plantnet.org/v2/identify/all'
        '?include-related-images=true&nb-results=5'
        '&api-key=${Uri.encodeComponent(apiKey)}',
      );
      final isPng = image.path.toLowerCase().endsWith('.png');
      final request = http.MultipartRequest('POST', uri)
        ..fields['organs'] = _selectedOrgan
        ..files.add(
          await http.MultipartFile.fromPath(
            'images',
            image.path,
            filename: isPng ? 'plant.png' : 'plant.jpg',
            contentType: MediaType('image', isPng ? 'png' : 'jpeg'),
          ),
        );

      final streamedResponse = await request.send().timeout(_apiTimeout);
      final response = await http.Response.fromStream(streamedResponse);

      if (!mounted) return;
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final matches = (data['results'] as List?) ?? [];
        setState(() {
          _results = matches;
          _remainingQuota = data['remainingIdentificationRequests'] is int
              ? data['remainingIdentificationRequests'] as int
              : null;
          _isScanning = false;
          _statusMessage = _results.isEmpty
              ? 'No matching species found. Try a clearer photo.'
              : 'Top matches found (tap any result for full details):';
        });
      } else if (response.statusCode == 404) {
        setState(() {
          _isScanning = false;
          _statusMessage =
              'No plant species detected in this photo. Please photograph a clear leaf, flower, fruit, or bark.';
        });
      } else if (response.statusCode == 401 || response.statusCode == 403) {
        setState(() {
          _isScanning = false;
          _statusMessage =
              'Invalid Pl@ntNet API key. Please check your key at my.plantnet.org.';
        });
      } else {
        setState(() {
          _isScanning = false;
          _statusMessage =
              'Pl@ntNet API Error (HTTP ${response.statusCode}). Please try again.';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isScanning = false;
        _statusMessage =
            'Connection failed. Please check your internet connection.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Plant & Leaf Scanner'),
        backgroundColor: const Color(0xFF1B5E20),
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _apiKeyController,
              decoration: InputDecoration(
                filled: true,
                fillColor: Colors.white,
                labelText: 'Pl@ntNet API Key',
                hintText: 'Paste your free key from my.plantnet.org',
                prefixIcon: const Icon(Icons.vpn_key),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Plant Part',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: _organOptions.map((organ) {
                final id = organ['id']!;
                return ChoiceChip(
                  label: Text(organ['label']!),
                  selected: _selectedOrgan == id,
                  onSelected: (selected) {
                    if (selected) setState(() => _selectedOrgan = id);
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isScanning
                        ? null
                        : () => _pickAndIdentify(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt),
                    label: const Text('Camera'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1B5E20),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isScanning
                        ? null
                        : () => _pickAndIdentify(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library),
                    label: const Text('Gallery'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
              ],
            ),
            if (_remainingQuota != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  'Remaining free scans today: $_remainingQuota',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                ),
              ),
            const SizedBox(height: 16),
            if (_selectedImage != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.file(
                  _selectedImage!,
                  height: 220,
                  fit: BoxFit.cover,
                ),
              ),
            const SizedBox(height: 16),
            if (_isScanning)
              const Center(child: CircularProgressIndicator())
            else
              Text(
                _statusMessage,
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
              ),
            const SizedBox(height: 12),
            ..._results.map((item) {
              if (item is! Map) return const SizedBox.shrink();
              final species =
                  item['species'] is Map ? item['species'] as Map : {};
              final sciName =
                  species['scientificNameWithoutAuthor']?.toString() ??
                      'Unknown';
              final commonList = (species['commonNames'] as List?) ?? [];
              final commonName =
                  commonList.isNotEmpty ? commonList.first.toString() : sciName;
              final allCommonNames = commonList.join(', ');
              final family =
                  species['family']?['scientificNameWithoutAuthor']?.toString();
              final genus =
                  species['genus']?['scientificNameWithoutAuthor']?.toString();
              final scoreVal =
                  item['score'] is num ? (item['score'] as num).toDouble() : 0.0;
              final score = (scoreVal * 100).toStringAsFixed(1);

              String? matchThumb;
              final images = item['images'];
              if (images is List && images.isNotEmpty && images.first is Map) {
                final firstImg = images.first as Map;
                final imgUrl = firstImg['url'];
                if (imgUrl is Map) {
                  matchThumb =
                      imgUrl['m']?.toString() ?? imgUrl['s']?.toString();
                }
              }

              return Card(
                color: Colors.white,
                margin: const EdgeInsets.only(bottom: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                child: ListTile(
                  contentPadding: const EdgeInsets.all(10),
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: matchThumb != null
                        ? Image.network(
                            matchThumb,
                            width: 56,
                            height: 56,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => _scoreBadge(score),
                          )
                        : _scoreBadge(score),
                  ),
                  title: Row(
                    children: [
                      Expanded(
                        child: Text(
                          commonName,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.green.shade50,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '$score%',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1B5E20),
                          ),
                        ),
                      ),
                    ],
                  ),
                  subtitle: Text(
                    allCommonNames.isNotEmpty
                        ? '$sciName • $allCommonNames'
                        : sciName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => TreeDetailScreen(
                          tree: TreeItem(
                            title: commonName,
                            scientificName: sciName,
                            subtitle: allCommonNames,
                            imageUrl: matchThumb,
                            family: family,
                            genus: genus,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _scoreBadge(String score) {
    return Container(
      width: 56,
      height: 56,
      color: Colors.green.shade50,
      alignment: Alignment.center,
      child: Text(
        '$score%',
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: Color(0xFF1B5E20),
        ),
      ),
    );
  }
}
