import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

// =============================================================================
// API CONFIGURATION — Change this single constant when switching environments:
//   - Android Emulator (local API):  'http://10.0.2.2:8000'
//   - Real Phone (same Wi-Fi):       'http://<YOUR_PC_IP>:8000'
//   - Hugging Face Spaces (live):    'https://<your-username>-<space>.hf.space'
// =============================================================================
const String apiBaseUrl = 'http://127.0.0.1:8000';

void main() {
  runApp(const DesmondFaceApp());
}

class DesmondFaceApp extends StatelessWidget {
  const DesmondFaceApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Desmond Face Detection',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.green),
        useMaterial3: true,
      ),
      home: const FaceDetectionScreen(),
    );
  }
}

class Detection {
  final String label;
  final double confidence;
  final List<double> box; // [x1, y1, x2, y2] in original image pixels

  Detection({
    required this.label,
    required this.confidence,
    required this.box,
  });

  factory Detection.fromJson(Map<String, dynamic> json) {
    final rawBox = (json['box'] as List<dynamic>)
        .map((e) => (e as num).toDouble())
        .toList();
    return Detection(
      label: json['label'] as String,
      confidence: (json['confidence'] as num).toDouble(),
      box: rawBox,
    );
  }

  Color get color {
    if (label == 'Desmond') return Colors.green;
    if (label == 'other_faces') return Colors.blue;
    if (label == 'Uncertain') return Colors.grey;
    return Colors.orange;
  }
}

class FaceDetectionScreen extends StatefulWidget {
  const FaceDetectionScreen({super.key});

  @override
  State<FaceDetectionScreen> createState() => _FaceDetectionScreenState();
}

class _FaceDetectionScreenState extends State<FaceDetectionScreen> {
  static const String _prefsKeyApiUrl = 'api_base_url';
  final ImagePicker _picker = ImagePicker();

  String _currentApiUrl = apiBaseUrl;
  File? _selectedImage;
  bool _isLoading = false;
  String? _errorMessage;
  bool _hasSearched = false;

  int? _imageWidth;
  int? _imageHeight;
  List<Detection> _detections = [];
  double _confThreshold = 0.5;

  @override
  void initState() {
    super.initState();
    _loadSavedApiUrl();
  }

  Future<void> _loadSavedApiUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefsKeyApiUrl);
    if (saved != null && saved.isNotEmpty && mounted) {
      setState(() {
        _currentApiUrl = saved;
      });
    }
  }

  String? _normalizeAndValidateUrl(String raw) {
    final trimmed = raw.trim().replaceAll(RegExp(r'/+$'), '');
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      return null;
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasAuthority) {
      return null;
    }
    return trimmed;
  }

  Future<void> _openSettingsDialog() async {
    final controller = TextEditingController(text: _currentApiUrl);
    String? validationError;
    String? testStatus;
    bool testSucceeded = false;
    bool isTesting = false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('API Server URL'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: controller,
                    keyboardType: TextInputType.url,
                    decoration: InputDecoration(
                      labelText: 'Server URL',
                      hintText: apiBaseUrl,
                      errorText: validationError,
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (_) {
                      if (validationError != null || testStatus != null) {
                        setDialogState(() {
                          validationError = null;
                          testStatus = null;
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: isTesting
                        ? null
                        : () async {
                            final normalized =
                                _normalizeAndValidateUrl(controller.text);
                            if (normalized == null) {
                              setDialogState(() {
                                validationError =
                                    'URL must start with http:// or https://';
                                testStatus = null;
                              });
                              return;
                            }
                            setDialogState(() {
                              isTesting = true;
                              validationError = null;
                              testStatus = null;
                            });
                            try {
                              final resp = await http
                                  .get(Uri.parse('$normalized/'))
                                  .timeout(const Duration(seconds: 8));
                              if (resp.statusCode == 200) {
                                setDialogState(() {
                                  isTesting = false;
                                  testSucceeded = true;
                                  testStatus = 'Connected! (HTTP 200)';
                                });
                              } else {
                                setDialogState(() {
                                  isTesting = false;
                                  testSucceeded = false;
                                  testStatus =
                                      'Server returned HTTP ${resp.statusCode}';
                                });
                              }
                            } catch (e) {
                              setDialogState(() {
                                isTesting = false;
                                testSucceeded = false;
                                testStatus = 'Connection failed: $e';
                              });
                            }
                          },
                    icon: isTesting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.wifi_find),
                    label: Text(isTesting ? 'Testing...' : 'Test connection'),
                  ),
                  if (testStatus != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      testStatus!,
                      style: TextStyle(
                        color: testSucceeded ? Colors.green : Colors.red,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () async {
                    final normalized =
                        _normalizeAndValidateUrl(controller.text);
                    if (normalized == null) {
                      setDialogState(() {
                        validationError =
                            'URL must start with http:// or https://';
                      });
                      return;
                    }
                    final prefs = await SharedPreferences.getInstance();
                    await prefs.setString(_prefsKeyApiUrl, normalized);
                    if (mounted) {
                      setState(() {
                        _currentApiUrl = normalized;
                      });
                    }
                    if (dialogContext.mounted) {
                      Navigator.of(dialogContext).pop();
                    }
                    if (this.context.mounted) {
                      ScaffoldMessenger.of(this.context).showSnackBar(
                        SnackBar(content: Text('API URL saved: $normalized')),
                      );
                    }
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _pickAndPredict(ImageSource source) async {
    try {
      final XFile? picked = await _picker.pickImage(source: source);
      if (picked == null) return; // User cancelled

      final file = File(picked.path);

      setState(() {
        _selectedImage = file;
        _isLoading = true;
        _errorMessage = null;
        _detections = [];
        _hasSearched = false;
      });

      await _sendToApi(file);
    } catch (e) {
      setState(() {
        _isLoading = false;
        _errorMessage = 'Could not access image: $e';
      });
    }
  }

  Future<void> _sendToApi(File imageFile) async {
    try {
      final uri = Uri.parse('$_currentApiUrl/predict');
      final request = http.MultipartRequest('POST', uri)
        ..fields['conf'] = _confThreshold.toStringAsFixed(2)
        ..files.add(await http.MultipartFile.fromPath('file', imageFile.path));

      final streamedResponse =
          await request.send().timeout(const Duration(seconds: 30));
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode != 200) {
        String detail = 'Server returned status ${response.statusCode}';
        try {
          final errJson = jsonDecode(response.body) as Map<String, dynamic>;
          if (errJson.containsKey('detail')) {
            detail = errJson['detail'].toString();
          }
        } catch (_) {}
        setState(() {
          _isLoading = false;
          _errorMessage = detail;
        });
        return;
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final width = (data['width'] as num).toInt();
      final height = (data['height'] as num).toInt();
      final rawDetections = data['detections'] as List<dynamic>;

      final parsed = rawDetections
          .map((item) => Detection.fromJson(item as Map<String, dynamic>))
          .toList();

      setState(() {
        _imageWidth = width;
        _imageHeight = height;
        _detections = parsed;
        _isLoading = false;
        _hasSearched = true;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
        _errorMessage =
            'Failed to reach API at $_currentApiUrl.\nMake sure the server is running.\n($e)';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Desmond Face Detection'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            tooltip: 'API Settings',
            onPressed: _openSettingsDialog,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Action buttons
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _isLoading
                        ? null
                        : () => _pickAndPredict(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library),
                    label: const Text('Gallery'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: _isLoading
                        ? null
                        : () => _pickAndPredict(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt),
                    label: const Text('Camera'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Confidence threshold slider
            Row(
              children: [
                Text('Confidence: ${(_confThreshold * 100).round()}%'),
                Expanded(
                  child: Slider(
                    value: _confThreshold,
                    min: 0.1,
                    max: 0.95,
                    divisions: 17,
                    label: '${(_confThreshold * 100).round()}%',
                    onChanged: (val) => setState(() => _confThreshold = val),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Image + bounding boxes overlay
            if (_selectedImage != null) ...[
              _buildImageWithBoxes(),
              const SizedBox(height: 16),
            ] else
              Container(
                height: 240,
                decoration: BoxDecoration(
                  color: Colors.grey.shade200,
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: const Text(
                  'Pick an image or take a photo to start',
                  style: TextStyle(color: Colors.black54),
                ),
              ),

            // Loading indicator
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(child: CircularProgressIndicator()),
              ),

            // Error banner
            if (_errorMessage != null)
              Card(
                color: Colors.red.shade50,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    _errorMessage!,
                    style: TextStyle(color: Colors.red.shade900),
                  ),
                ),
              ),

            // Results list or "no face detected"
            if (!_isLoading && _errorMessage == null && _hasSearched) ...[
              if (_detections.isEmpty)
                Card(
                  color: Colors.amber.shade50,
                  child: const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                      'No face detected. Try lowering the confidence slider.',
                      style: TextStyle(fontWeight: FontWeight.w500),
                    ),
                  ),
                )
              else ...[
                const Text(
                  'Detected Faces',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                ..._detections.map((det) {
                  final pct = '${(det.confidence * 100).toStringAsFixed(1)}%';
                  return Card(
                    child: ListTile(
                      leading: CircleAvatar(backgroundColor: det.color),
                      title: Text(
                        det.label,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: det.color,
                        ),
                      ),
                      trailing: Text(
                        pct,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildImageWithBoxes() {
    final width = _imageWidth;
    final height = _imageHeight;

    // Before API responds, show the image normally
    if (width == null || height == null || width == 0 || height == 0) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.file(_selectedImage!, fit: BoxFit.contain),
      );
    }

    // Maintain exact API image aspect ratio so bounding boxes align precisely
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: AspectRatio(
        aspectRatio: width / height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.file(_selectedImage!, fit: BoxFit.fill),
            CustomPaint(
              painter: BoundingBoxPainter(
                detections: _detections,
                apiWidth: width.toDouble(),
                apiHeight: height.toDouble(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class BoundingBoxPainter extends CustomPainter {
  final List<Detection> detections;
  final double apiWidth;
  final double apiHeight;

  BoundingBoxPainter({
    required this.detections,
    required this.apiWidth,
    required this.apiHeight,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final scaleX = size.width / apiWidth;
    final scaleY = size.height / apiHeight;

    for (final det in detections) {
      if (det.box.length < 4) continue;

      final left = det.box[0] * scaleX;
      final top = det.box[1] * scaleY;
      final right = det.box[2] * scaleX;
      final bottom = det.box[3] * scaleY;

      final rect = Rect.fromLTRB(left, top, right, bottom);
      final paint = Paint()
        ..color = det.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0;

      canvas.drawRect(rect, paint);

      // Draw label + confidence percentage tag
      final labelText = '${det.label} ${(det.confidence * 100).round()}%';
      final textPainter = TextPainter(
        text: TextSpan(
          text: labelText,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: ui.TextDirection.ltr,
      )..layout();

      const pad = 4.0;
      final labelHeight = textPainter.height + pad * 2;
      final labelTop = (top - labelHeight >= 0) ? top - labelHeight : top;

      final bgRect = Rect.fromLTWH(
        left,
        labelTop,
        textPainter.width + pad * 2,
        labelHeight,
      );
      canvas.drawRect(bgRect, Paint()..color = det.color);
      textPainter.paint(canvas, Offset(left + pad, labelTop + pad));
    }
  }

  @override
  bool shouldRepaint(covariant BoundingBoxPainter oldDelegate) {
    return oldDelegate.detections != detections ||
        oldDelegate.apiWidth != apiWidth ||
        oldDelegate.apiHeight != apiHeight;
  }
}
