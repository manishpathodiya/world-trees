import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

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
          _error = 'Failed to load data (Error ${response.statusCode}). Please try again.';
          _isLoading = false;
        });
      }
    } catch (e) {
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
        backgroundColor: Colors.green.shade700,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.camera_alt),
            tooltip: 'Scan Leaf',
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
        backgroundColor: Colors.green.shade700,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.document_scanner),
        label: const Text('Scan Leaf'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12.0),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search any tree (e.g. Neem, Oak, Pine)...',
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
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Text(_error, textAlign: TextAlign.center),
                        ),
                      )
                    : _trees.isEmpty
                        ? const Center(child: Text('No trees found.'))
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
  String _statusMessage = 'Take a clear photo of a leaf to identify the tree.';
  List<dynamic> _results = [];

  Future<void> _pickAndIdentify(ImageSource source) async {
    final apiKey = _apiKeyController.text.trim();
    if (apiKey.isEmpty) {
      setState(() {
        _statusMessage = 'Please enter your free Pl@ntNet API key first (get it from my.plantnet.org).';
      });
      return;
    }

    final XFile? image = await _picker.pickImage(
      source: source,
      imageQuality: 80,
      maxWidth: 1024,
    );
    if (image == null) return;

    setState(() {
      _selectedImage = File(image.path);
      _isScanning = true;
      _statusMessage = 'Identifying leaf with Pl@ntNet AI...';
      _results = [];
    });

    try {
      final uri = Uri.parse(
        'https://my-api.plantnet.org/v2/identify/all?api-key=${Uri.encodeComponent(apiKey)}',
      );
      final request = http.MultipartRequest('POST', uri)
        ..fields['organs'] = 'leaf'
        ..files.add(await http.MultipartFile.fromPath('images', image.path));

      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final matches = data['results'] ?? [];
        setState(() {
          _results = matches.take(5).toList();
          _isScanning = false;
          _statusMessage = _results.isEmpty
              ? 'No matching tree species found. Try a clearer leaf photo.'
              : 'Top matches found:';
        });
      } else {
        setState(() {
          _isScanning = false;
          _statusMessage = 'API Error (${response.statusCode}): Check your Pl@ntNet API key or try another photo.';
        });
      }
    } catch (e) {
      setState(() {
        _isScanning = false;
        _statusMessage = 'Connection failed. Please check your internet connection.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Leaf Scanner (Pl@ntNet)'),
        backgroundColor: Colors.green.shade700,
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
                labelText: 'Pl@ntNet API Key',
                hintText: 'Paste your free key from my.plantnet.org',
                prefixIcon: const Icon(Icons.vpn_key),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isScanning ? null : () => _pickAndIdentify(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt),
                    label: const Text('Camera'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green.shade700,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isScanning ? null : () => _pickAndIdentify(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library),
                    label: const Text('Gallery'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
              ],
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
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
              ),
            const SizedBox(height: 12),
            ..._results.map((item) {
              final species = item['species'] ?? {};
              final sciName = species['scientificNameWithoutAuthor'] ?? 'Unknown';
              final commonNames = (species['commonNames'] as List?)?.join(', ') ?? '';
              final family = species['family']?['scientificNameWithoutAuthor'] ?? 'N/A';
              final genus = species['genus']?['scientificNameWithoutAuthor'] ?? 'N/A';
              final score = ((item['score'] ?? 0) * 100).toStringAsFixed(1);

              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Colors.green.shade100,
                    child: Text(
                      '$score%',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Colors.green,
                      ),
                    ),
                  ),
                  title: Text(sciName, style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(commonNames.isNotEmpty ? commonNames : 'Family: $family'),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => TreeDetailScreen(
                          treeData: {
                            'canonicalName': sciName,
                            'family': family,
                            'genus': genus,
                            'order': 'N/A',
                          },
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
}

class TreeDetailScreen extends StatefulWidget {
  final Map<String, dynamic> treeData;
  const TreeDetailScreen({super.key, required this.treeData});

  @override
  State<TreeDetailScreen> createState() => _TreeDetailScreenState();
}

class _TreeDetailScreenState extends State<TreeDetailScreen> {
  String _description = 'Loading information...';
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
          _description = data['extract'] ?? 'No detailed summary available for this tree.';
          _imageUrl = data['originalimage']?['source'] ?? data['thumbnail']?['source'];
        });
      } else {
        setState(() {
          _description = 'Detailed information for this species was not found on Wikipedia.';
        });
      }
    } catch (e) {
      setState(() {
        _description = 'Error loading details. Please check your internet connection.';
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
