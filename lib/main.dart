import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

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
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.green),
        useMaterial3: true,
      ),
      home: const TreeHomeScreen(),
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
  List<dynamic> _trees = [];
  bool _isLoading = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _searchTrees('Ficus');
  }

  Future<void> _searchTrees(String query) async {
    if (query.trim().isEmpty) return;
    setState(() {
      _isLoading = true;
      _error = '';
    });

    try {
      final url = Uri.parse(
        'https://api.gbif.org/v1/species/search?q=${Uri.encodeComponent(query)}&rank=SPECIES&kingdomKey=6&limit=25',
      );
      final response = await http.get(url);

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        setState(() {
          _trees = data['results'] ?? [];
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = 'Data load nahi ho paya. Dobara try karein.';
          _isLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        _error = 'Internet connection check karein.';
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('World Trees Encyclopedia'),
        backgroundColor: Colors.green.shade700,
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12.0),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Koi bhi tree search karein (e.g. Neem, Oak, Pine)...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.send),
                  onPressed: () => _searchTrees(_searchController.text),
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onSubmitted: _searchTrees,
            ),
          ),
          SizedBox(
            height: 45,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: ['Neem', 'Banyan', 'Mango', 'Oak', 'Pine', 'Maple', 'Teak']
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
          const SizedBox(height: 8),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error.isNotEmpty
                    ? Center(child: Text(_error))
                    : _trees.isEmpty
                        ? const Center(child: Text('Koi tree nahi mila.'))
                        : ListView.builder(
                            itemCount: _trees.length,
                            itemBuilder: (context, index) {
                              final tree = _trees[index];
                              final sciName = tree['canonicalName'] ??
                                  tree['scientificName'] ??
                                  'Unknown';
                              final family = tree['family'] ?? 'N/A';

                              return Card(
                                margin: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 6),
                                child: ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: Colors.green.shade100,
                                    child: const Icon(Icons.park,
                                        color: Colors.green),
                                  ),
                                  title: Text(
                                    sciName,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold),
                                  ),
                                  subtitle: Text('Family: $family'),
                                  trailing: const Icon(Icons.arrow_forward_ios,
                                      size: 16),
                                  onTap: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            TreeDetailScreen(treeData: tree),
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
}

class TreeDetailScreen extends StatefulWidget {
  final Map<String, dynamic> treeData;
  const TreeDetailScreen({super.key, required this.treeData});

  @override
  State<TreeDetailScreen> createState() => _TreeDetailScreenState();
}

class _TreeDetailScreenState extends State<TreeDetailScreen> {
  String _description = 'Information load ho rahi hai...';
  String? _imageUrl;

  @override
  void initState() {
    super.initState();
    _fetchWikiDetails();
  }

  Future<void> _fetchWikiDetails() async {
    final sciName = widget.treeData['canonicalName'] ??
        widget.treeData['scientificName'] ??
        '';
    if (sciName.isEmpty) return;

    try {
      final url = Uri.parse(
        'https://en.wikipedia.org/api/rest_v1/page/summary/${Uri.encodeComponent(sciName)}',
      );
      final response = await http.get(url);

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        setState(() {
          _description = data['extract'] ?? 'Is tree ki detailed summary available nahi hai.';
          _imageUrl = data['originalimage']?['source'] ?? data['thumbnail']?['source'];
        });
      } else {
        setState(() {
          _description = 'Wikipedia par is species ki detailed info nahi mili.';
        });
      }
    } catch (e) {
      setState(() {
        _description = 'Details load karne mein error aaya.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final sciName = widget.treeData['canonicalName'] ?? 'Unknown Tree';
    final family = widget.treeData['family'] ?? 'N/A';
    final genus = widget.treeData['genus'] ?? 'N/A';
    final order = widget.treeData['order'] ?? 'N/A';

    return Scaffold(
      appBar: AppBar(
        title: Text(sciName),
        backgroundColor: Colors.green.shade700,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_imageUrl != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(
                  _imageUrl!,
                  height: 220,
                  width: double.infinity,
                  fit: BoxFit.cover,
                ),
              )
            else
              Container(
                height: 180,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.park, size: 80, color: Colors.green),
              ),
            const SizedBox(height: 16),
            Text(
              sciName,
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            _infoRow('Family', family),
            _infoRow('Genus', genus),
            _infoRow('Order', order),
            const Divider(height: 30),
            const Text(
              'About this Tree',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              _description,
              style: const TextStyle(fontSize: 15, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Text('$label: ', style: const TextStyle(fontWeight: FontWeight.bold)),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }
}
// end_of_file_padding_12345
