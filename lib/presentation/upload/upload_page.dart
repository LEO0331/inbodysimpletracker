import 'dart:io';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:provider/provider.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'dart:developer' as developer;
import '../../logic/providers/mqtt_provider.dart';
import '../../logic/providers/auth_provider.dart';
import '../../data/models/inbody_report.dart';
import '../../data/services/firestore_service.dart';
import '../../core/utils/inbody_parser.dart';
import '../../core/services/file_service.dart';

class UploadPage extends StatefulWidget {
  final FirebaseFirestore? firestore;
  final FileService? fileService;
  const UploadPage({super.key, this.firestore, this.fileService});

  @override
  State<UploadPage> createState() => UploadPageState();
}

class UploadPageState extends State<UploadPage> {
  XFile? _imageFile;
  Uint8List? _fileBytes;
  String _extractedText = "";
  Map<String, dynamic> _parsedMetrics = {};
  bool _isProcessing = false;
  bool _reviewOpen = false;
  String? _selectedFileName;
  bool _isPdf = false;

  late final FileService _fileService;

  @override
  void initState() {
    super.initState();
    _fileService = widget.fileService ?? FileService();
  }

  // ===== Unified file picker: supports images AND PDFs =====
  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'bmp', 'gif', 'pdf'],
      withData: true, // needed for web to get bytes
    );

    if (!mounted) return;
    if (result != null && result.files.isNotEmpty) {
      final file = result.files.first;
      final bytes = file.bytes;
      final name = file.name.toLowerCase();
      final isPdf = name.endsWith('.pdf');

      setState(() {
        _fileBytes = bytes;
        _selectedFileName = file.name;
        _isPdf = isPdf;
        _imageFile = null; // clear old image_picker reference
        _extractedText = "";
        _parsedMetrics = {};
      });

      if (bytes != null) {
        if (isPdf) {
          await processPdf(bytes);
        } else {
          await processImageBytes(bytes, kIsWeb ? null : file.path);
        }
      }
    }
  }

  @visibleForTesting
  Future<void> processImageBytes(Uint8List bytes, String? filePath) =>
      _extract(() => _fileService.recognizeImage(bytes, filePath));
  @visibleForTesting
  Future<void> processPdf(Uint8List bytes) =>
      _extract(() => _fileService.extractPdfText(bytes));
  Future<void> _extract(Future<String> Function() extract) async {
    if (!mounted || _isProcessing || _reviewOpen) return;
    setState(() { _isProcessing = true; _parsedMetrics = {}; _extractedText = ''; });
    final owner = context.read<AuthProvider>().user?.uid;
    try {
      final text = await extract();
      if (!mounted || context.read<AuthProvider>().user?.uid != owner) return;
      setState(() {
        _extractedText = text.isEmpty ? 'No text recognized. Please use manual entry.' : text;
        _parsedMetrics = InbodyParser.parseCandidate(text);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _extractedText = 'Extraction failed. Please use manual entry.');
      developer.log('report_extraction_failed', name: 'upload_page');
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
    if (mounted && context.read<AuthProvider>().user?.uid == owner) unawaited(_showManualInputDialog());
  }

  Future<void> _showManualInputDialog() async {
    if (_reviewOpen || _isProcessing || !mounted) return;
    _reviewOpen = true;
    final owner = context.read<AuthProvider>().user?.uid;
    final keys = ['weight', 'bodyFatPercent', 'muscleMass', 'visceralFat', 'reportDate'];
    final controllers = {for (final key in keys) key: TextEditingController(text: _parsedMetrics[key]?.toString() ?? '')};
    bool saving = false;
    String? error;
    final navigator = Navigator.of(context, rootNavigator: true);
    final route = DialogRoute<void>(
        context: context, barrierDismissible: false,
        themes: InheritedTheme.capture(from: context, to: navigator.context),
        builder: (dialogContext) => StatefulBuilder(builder: (dialogContext, update) => PopScope(
          canPop: !saving,
          child: AlertDialog(
            title: const Text('Manual Input'),
            content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('Review all measurements and the report date before saving. Missing values must be entered, not guessed.'),
              _buildManualTextField(controllers['weight']!, 'weight (kg)', Icons.monitor_weight),
              _buildManualTextField(controllers['bodyFatPercent']!, 'bodyFatPercent (%)', Icons.pie_chart),
              _buildManualTextField(controllers['muscleMass']!, 'muscleMass (kg)', Icons.fitness_center),
              _buildManualTextField(controllers['visceralFat']!, 'visceralFat', Icons.opacity),
              TextField(controller: controllers['reportDate'], decoration: const InputDecoration(labelText: 'Report date (YYYY-MM-DD HH:mm)')),
              if (error != null) Text(error!),
            ])),
            actions: [
              TextButton(onPressed: saving ? null : () => Navigator.pop(dialogContext), child: const Text('cancel')),
              ElevatedButton(onPressed: saving ? null : () async {
                final metrics = {for (final key in keys) key: controllers[key]!.text.trim()};
                final report = InbodyReport.tryValidated('', metrics);
                if (report == null || owner == null || !mounted || context.read<AuthProvider>().user?.uid != owner) {
                  update(() => error = 'Check the date, all measurements and your signed-in account.');
                  return;
                }
                update(() { saving = true; error = null; });
                try {
                  await FirestoreService(db: widget.firestore).addReport(owner, report);
                  if (!mounted || !dialogContext.mounted) return;
                  if (context.read<AuthProvider>().user?.uid != owner) { Navigator.pop(dialogContext); return; }
                  setState(() => _parsedMetrics = {...report.toMap(), 'reportDate': report.reportDate.toIso8601String()});
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('The data has been successfully saved to the cloud.')));
                  Navigator.pop(dialogContext);
                } catch (_) {
                  developer.log('report_save_failed', name: 'upload_page');
                  if (dialogContext.mounted) update(() { saving = false; error = 'Save not confirmed. Retry the same reviewed values.'; });
                }
              }, child: Text(saving ? 'Saving…' : 'confirm')),
            ],
          ),
        )),
    );
    try {
      await navigator.push(route);
      // The pop result resolves before the reverse animation removes the fields.
      await route.completed;
    } finally {
      for (final controller in controllers.values) { controller.dispose(); }
      _reviewOpen = false;
    }
  }

  // ===== Logout =====
  Future<void> _handleLogout() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final mqtt = Provider.of<MqttProvider>(context, listen: false);
    final navigator = Navigator.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Logout"),
        content: const Text("Are you sure you want to logout?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text("Logout"),
          ),
        ],
      ),
    );

    if (confirmed ?? false) {
      await auth.logout();
      mqtt.disconnect();
      if (mounted) {
        navigator.pushNamedAndRemoveUntil('/', (route) => false);
      }
    }
  }

  @override
  void dispose() {
    if (widget.fileService == null) {
      _fileService.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text("InBody Report Analysis"),
        elevation: 0,
        actions: [
          // Dashboard button
          Tooltip(
            message: 'View Dashboard',
            child: IconButton(
              icon: const Icon(Icons.dashboard),
              onPressed: () {
                Navigator.pushNamed(context, '/dashboard');
              },
            ),
          ),
          // User profile button
          Tooltip(
            message: 'User: ${auth.user?.email ?? "Unknown"}',
            child: PopupMenuButton<String>(
              onSelected: (value) {
                if (value == 'logout') {
                  _handleLogout();
                }
              },
              itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
                PopupMenuItem<String>(
                  value: 'profile',
                  enabled: false,
                  child: Row(
                    children: [
                      const Icon(Icons.person, size: 20),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Profile',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Text(
                            auth.user?.email ?? 'Unknown',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.grey,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const PopupMenuDivider(),
                PopupMenuItem<String>(
                  value: 'logout',
                  child: Row(
                    children: [
                      const Icon(Icons.logout, size: 20, color: Colors.red),
                      const SizedBox(width: 12),
                      const Text('Logout', style: TextStyle(color: Colors.red)),
                    ],
                  ),
                ),
              ],
              icon: CircleAvatar(
                radius: 16,
                backgroundColor: Theme.of(context).primaryColor,
                child: Text(
                  (auth.user?.email?.substring(0, 1) ?? 'U').toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Container(
              height: 350,
              width: double.infinity,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.grey),
                borderRadius: BorderRadius.circular(12),
              ),
              child: _buildFilePreview(),
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.spaceEvenly,
              children: [
                ElevatedButton.icon(
                  icon: const Icon(Icons.upload_file),
                  label: const Text("Upload Image / PDF"),
                  onPressed: _isProcessing ? null : _pickFile,
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.edit),
                  label: const Text("Manual Entry"),
                  onPressed: _isProcessing ? null : _showManualInputDialog,
                ),
              ],
            ),
            if (_isProcessing) ...[
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    "Processing... please wait",
                    style: TextStyle(color: Colors.blue[700]),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 20),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _extractedText,
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const Divider(),
                if (_parsedMetrics.isNotEmpty) ...[
                  _buildMetricTile("weight", "${_parsedMetrics["weight"]} kg"),
                  _buildMetricTile(
                    "bodyFatPercent",
                    "${_parsedMetrics["bodyFatPercent"]} %",
                  ),
                  _buildMetricTile(
                    "muscleMass",
                    "${_parsedMetrics["muscleMass"]} kg",
                  ),
                  _buildMetricTile(
                    "visceralFat",
                    "${_parsedMetrics["visceralFat"]}",
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ===== File preview (images or PDF placeholder) =====
  Widget _buildFilePreview() {
    if (_fileBytes == null && _imageFile == null) {
      return Container(
        color: Colors.grey[200],
        child: Stack(
          alignment: Alignment.center,
          children: [
            Image.asset(
              "assets/images/sample_report_thumb.webp",
              fit: BoxFit.contain,
              width: double.infinity,
              filterQuality: FilterQuality.low,
            ),
            Image.asset(
              "assets/images/sample_report.webp",
              fit: BoxFit.contain,
              width: double.infinity,
              filterQuality: FilterQuality.medium,
              frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
                if (wasSynchronouslyLoaded || frame != null) {
                  return AnimatedOpacity(
                    opacity: 1,
                    duration: const Duration(milliseconds: 220),
                    child: child,
                  );
                }
                return const SizedBox.shrink();
              },
            ),
            Positioned(
              top: 10,
              right: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  "SAMPLE",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    // PDF selected → show icon + filename
    if (_isPdf) {
      return Container(
        color: Colors.grey[100],
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.picture_as_pdf, size: 80, color: Colors.red),
              const SizedBox(height: 12),
              Text(
                _selectedFileName ?? "PDF File",
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    // Image selected
    return Container(
      color: Colors.black,
      child: _fileBytes != null
          ? Image.memory(_fileBytes!, fit: BoxFit.contain)
          : !kIsWeb && _imageFile != null
          ? Image.file(File(_imageFile!.path), fit: BoxFit.contain)
          : const Center(
              child: Text(
                "Failed to load preview.",
                style: TextStyle(color: Colors.white),
              ),
            ),
    );
  }

  // ===== Metric tile =====
  Widget _buildMetricTile(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.blue.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Row(
              children: [
                const Icon(
                  Icons.check_circle_outline,
                  size: 16,
                  color: Colors.blue,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontWeight: FontWeight.w500,
                      fontSize: 15,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
              color: Colors.blue,
            ),
          ),
        ],
      ),
    );
  }

  // ===== Manual text field =====
  Widget _buildManualTextField(
    TextEditingController controller,
    String label,
    IconData icon,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextField(
        controller: controller,
        autofocus: false,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon, color: Colors.blue),
          filled: true,
          fillColor: Colors.grey[50],
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Colors.blue, width: 2),
          ),
        ),
      ),
    );
  }
}
