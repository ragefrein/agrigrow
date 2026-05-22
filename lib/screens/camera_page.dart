import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import '../theme/app_theme.dart';
import '../services/api_service.dart';
import 'paywall_screen.dart';

class CameraPage extends StatefulWidget {
  const CameraPage({super.key});

  @override
  State<CameraPage> createState() => _CameraPageState();
}

class _CameraPageState extends State<CameraPage> with TickerProviderStateMixin {
  CameraController? _cameraController;
  List<CameraDescription> _cameras = [];
  bool _isCameraInitialized = false;
  bool _isAnalyzing = false;
  bool _hasResult = false;
  Map<String, dynamic>? _result;
  File? _capturedImage;

  final ApiService _apiService = ApiService();

  late AnimationController _scanAnimController;
  late Animation<double> _scanAnimation;
  late AnimationController _resultSlideController;
  late Animation<Offset> _resultSlideAnimation;

  @override
  void initState() {
    super.initState();

    // Scan line animation
    _scanAnimController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
    _scanAnimation = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _scanAnimController, curve: Curves.easeInOut),
    );

    // Result slide-up animation
    _resultSlideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _resultSlideAnimation = Tween<Offset>(
      begin: const Offset(0, 1),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _resultSlideController, curve: Curves.easeOutCubic),
    );

    _initCamera();
  }

  Future<void> _initCamera() async {
    try {
      _cameras = await availableCameras();
      if (_cameras.isNotEmpty) {
        _cameraController = CameraController(
          _cameras[0],
          ResolutionPreset.medium,
          enableAudio: false,
          imageFormatGroup: ImageFormatGroup.jpeg,
        );
        await _cameraController!.initialize();
        if (mounted) {
          setState(() {
            _isCameraInitialized = true;
          });
        }
      }
    } catch (e) {
      debugPrint('Camera init error: $e');
    }
  }

  Future<bool> _canScan() async {
    // Check if premium
    final isPremium = await _apiService.isPremium();
    if (isPremium) return true;

    // Not premium, check backend limit
    final allowed = await _apiService.checkScanLimit();
    if (!allowed) {
      if (mounted) {
        // Show Paywall
        final purchased = await Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const PaywallScreen()),
        );
        return purchased == true; // if they purchased on paywall, let them scan
      }
    }
    return true; // backend allowed
  }

  Future<void> _captureAndAnalyze() async {
    if (_isAnalyzing) return;

    final canScan = await _canScan();
    if (!canScan) return;

    setState(() {
      _isAnalyzing = true;
      _hasResult = false;
    });

    try {
      File? imageFile;

      if (_cameraController != null && _cameraController!.value.isInitialized) {
        final xFile = await _cameraController!.takePicture();
        imageFile = File(xFile.path);
      } else {
        // Fallback: pick from gallery
        final picker = ImagePicker();
        final picked = await picker.pickImage(source: ImageSource.gallery);
        if (picked != null) {
          imageFile = File(picked.path);
        }
      }

      if (imageFile != null) {
        _capturedImage = imageFile;
        final isPremium = await _apiService.isPremium();
        final result = await _apiService.analyzeImage(imageFile, isPremium);

        if (mounted) {
          setState(() {
            _isAnalyzing = false;
            if (result != null) {
              _hasResult = true;
              _result = result;
              _resultSlideController.forward();
            } else {
              _hasResult = false;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Gagal menganalisis gambar. Pastikan server merespons dengan baik.'),
                  backgroundColor: Colors.red,
                ),
              );
            }
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _isAnalyzing = false;
          });
        }
      }
    } catch (e) {
      debugPrint('Capture error: $e');
      if (mounted) {
        setState(() {
          _isAnalyzing = false;
        });
      }
    }
  }

  void _retake() {
    _resultSlideController.reverse().then((_) {
      if (mounted) {
        setState(() {
          _hasResult = false;
          _result = null;
          _capturedImage = null;
        });
      }
    });
  }

  Future<void> _pickFromGallery() async {
    if (_isAnalyzing) return;

    final canScan = await _canScan();
    if (!canScan) return;

    setState(() {
      _isAnalyzing = true;
      _hasResult = false;
    });

    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(source: ImageSource.gallery);
      if (picked != null) {
        final imageFile = File(picked.path);
        _capturedImage = imageFile;
        final isPremium = await _apiService.isPremium();
        final result = await _apiService.analyzeImage(imageFile, isPremium);

        if (mounted) {
          setState(() {
            _isAnalyzing = false;
            if (result != null) {
              _hasResult = true;
              _result = result;
              _resultSlideController.forward();
            } else {
              _hasResult = false;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Gagal menganalisis gambar dari galeri.'),
                  backgroundColor: Colors.red,
                ),
              );
            }
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _isAnalyzing = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isAnalyzing = false;
        });
      }
    }
  }



  @override
  void dispose() {
    _cameraController?.dispose();
    _scanAnimController.dispose();
    _resultSlideController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // ─── Camera Preview / Captured Image ──────────────────
          Positioned.fill(
            child: _hasResult && _capturedImage != null
                ? Image.file(
                    _capturedImage!,
                    fit: BoxFit.cover,
                  )
                : _isCameraInitialized
                    ? CameraPreview(_cameraController!)
                    : Container(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Color(0xFF1B4332),
                              Color(0xFF2D6A4F),
                              Color(0xFF40916C),
                            ],
                          ),
                        ),
                        child: const Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.photo_camera,
                                  size: 64, color: Colors.white38),
                              SizedBox(height: 16),
                              Text(
                                'Memuat kamera...',
                                style: TextStyle(
                                  color: Colors.white60,
                                  fontSize: 16,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
          ),

          // ─── Gradient Scrim ───────────────────────────────────
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.4),
                      Colors.transparent,
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.2),
                    ],
                    stops: const [0.0, 0.25, 0.75, 1.0],
                  ),
                ),
              ),
            ),
          ),

          // ─── Top Controls ─────────────────────────────────────
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _GlassButton(
                      icon: Icons.close,
                      onTap: () {},
                    ),
                    _GlassChip(
                      icon: Icons.flash_auto,
                      label: 'Auto',
                    ),
                    _GlassButton(
                      icon: Icons.collections,
                      onTap: _pickFromGallery,
                    ),
                  ],
                ),
              ),
            ),
          ),

          // ─── Scanning Overlay ─────────────────────────────────
          if (!_hasResult)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 100),
                child: _ScannerOverlay(
                  animation: _scanAnimation,
                  isAnalyzing: _isAnalyzing,
                ),
              ),
            ),

          // ─── Instruction Text ─────────────────────────────────
          if (!_hasResult && !_isAnalyzing)
            Positioned(
              left: 0,
              right: 0,
              bottom: MediaQuery.of(context).size.height * 0.28,
              child: Center(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                        color: Colors.white.withValues(alpha: 0.15)),
                  ),
                  child: Text(
                    'Arahkan kamera ke daun atau tumbuhan',
                    style: GoogleFonts.plusJakartaSans(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),

          // ─── Loading Indicator ────────────────────────────────
          if (_isAnalyzing)
            Center(
              child: Container(
                padding: const EdgeInsets.all(32),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                      color: Colors.white.withValues(alpha: 0.1)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(
                      width: 48,
                      height: 48,
                      child: CircularProgressIndicator(
                        color: AppTheme.primaryFixedDim,
                        strokeWidth: 3,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Menganalisis...',
                      style: GoogleFonts.plusJakartaSans(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // ─── Capture Button ───────────────────────────────────
          if (!_hasResult)
            Positioned(
              bottom: 100,
              left: 0,
              right: 0,
              child: Center(
                child: GestureDetector(
                  onTap: _captureAndAnalyze,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 4),
                      color: _isAnalyzing
                          ? Colors.white.withValues(alpha: 0.3)
                          : Colors.white.withValues(alpha: 0.2),
                    ),
                    child: Center(
                      child: Container(
                        width: 56,
                        height: 56,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),

          // ─── Result Card ──────────────────────────────────────
          if (_hasResult && _result != null)
            Positioned(
              bottom: 100,
              left: 12,
              right: 12,
              height: MediaQuery.of(context).size.height * 0.52,
              child: SlideTransition(
                position: _resultSlideAnimation,
                child: _ResultCard(
                  result: _result!,
                  onRetake: _retake,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ─── Glass Button ─────────────────────────────────────────────────────
class _GlassButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _GlassButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
        ),
        child: Icon(icon, color: Colors.white, size: 22),
      ),
    );
  }
}

// ─── Glass Chip ───────────────────────────────────────────────────────
class _GlassChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const _GlassChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white, size: 18),
          const SizedBox(width: 6),
          Text(
            label,
            style: GoogleFonts.plusJakartaSans(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Scanner Overlay ──────────────────────────────────────────────────
class _ScannerOverlay extends StatelessWidget {
  final Animation<double> animation;
  final bool isAnalyzing;

  const _ScannerOverlay({
    required this.animation,
    required this.isAnalyzing,
  });

  @override
  Widget build(BuildContext context) {
    const double boxSize = 280;
    return SizedBox(
      width: boxSize,
      height: boxSize,
      child: Stack(
        children: [
          // Inner fill
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                color: AppTheme.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                    color: AppTheme.primary.withValues(alpha: 0.25)),
              ),
            ),
          ),

          // Corner marks
          _CornerMark(alignment: Alignment.topLeft),
          _CornerMark(alignment: Alignment.topRight),
          _CornerMark(alignment: Alignment.bottomLeft),
          _CornerMark(alignment: Alignment.bottomRight),

          // Scan line
          if (!isAnalyzing)
            AnimatedBuilder(
              animation: animation,
              builder: (context, child) {
                return Positioned(
                  top: animation.value * (boxSize - 4),
                  left: 16,
                  right: 16,
                  child: Container(
                    height: 2,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.transparent,
                          AppTheme.primary.withValues(alpha: 0.6),
                          AppTheme.primaryFixedDim,
                          AppTheme.primary.withValues(alpha: 0.6),
                          Colors.transparent,
                        ],
                      ),
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                );
              },
            ),

          // Center reticle
          Center(
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                    color: AppTheme.primary.withValues(alpha: 0.4)),
              ),
              child: Center(
                child: Container(
                  width: 4,
                  height: 4,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppTheme.primary,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Corner Mark ──────────────────────────────────────────────────────
class _CornerMark extends StatelessWidget {
  final Alignment alignment;

  const _CornerMark({required this.alignment});

  @override
  Widget build(BuildContext context) {
    final isTop = alignment.y < 0;
    final isLeft = alignment.x < 0;

    return Positioned(
      top: isTop ? 0 : null,
      bottom: isTop ? null : 0,
      left: isLeft ? 0 : null,
      right: isLeft ? null : 0,
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          border: Border(
            top: isTop
                ? const BorderSide(color: AppTheme.primary, width: 4)
                : BorderSide.none,
            bottom: !isTop
                ? const BorderSide(color: AppTheme.primary, width: 4)
                : BorderSide.none,
            left: isLeft
                ? const BorderSide(color: AppTheme.primary, width: 4)
                : BorderSide.none,
            right: !isLeft
                ? const BorderSide(color: AppTheme.primary, width: 4)
                : BorderSide.none,
          ),
          borderRadius: BorderRadius.only(
            topLeft: isTop && isLeft
                ? const Radius.circular(20)
                : Radius.zero,
            topRight: isTop && !isLeft
                ? const Radius.circular(20)
                : Radius.zero,
            bottomLeft: !isTop && isLeft
                ? const Radius.circular(20)
                : Radius.zero,
            bottomRight: !isTop && !isLeft
                ? const Radius.circular(20)
                : Radius.zero,
          ),
        ),
      ),
    );
  }
}

// ─── Result Card ──────────────────────────────────────────────────────
class _ResultCard extends StatelessWidget {
  final Map<String, dynamic> result;
  final VoidCallback onRetake;

  const _ResultCard({required this.result, required this.onRetake});

  @override
  Widget build(BuildContext context) {
    final nama = result['nama_tumbuhan'] as String? ?? 'Unknown';
    final kondisi = result['kondisi'] as String? ?? 'Tidak diketahui';
    final deskripsiPenyebab = result['deskripsi_penyebab'] as String? ?? '-';
    final penanganan = result['penanganan'] as String? ?? '-';
    final zatAktif = result['zat_aktif'] as String? ?? '-';
    final rekomendasiObat = (result['rekomendasi_obat'] as List<dynamic>?)?.cast<String>() ?? [];
    
    final isHealthy = kondisi.toLowerCase().contains('sehat');

    return Container(
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F4F1), // Cream background
        borderRadius: BorderRadius.circular(32),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 24,
            offset: const Offset(0, -10),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.max,
        children: [
          // Drag handle
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 16, bottom: 16),
              width: 48,
              height: 5,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),

          // Keep long diagnosis details inside the bottom sheet.
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ─── Header ──────────────────────────────────────
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              nama,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 24,
                                fontWeight: FontWeight.w700,
                                color: Colors.black87,
                                letterSpacing: -0.5,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              isHealthy ? 'Tanaman Sehat' : kondisi,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: isHealthy ? const Color(0xFF2D6A4F) : const Color(0xFFD00000),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isHealthy ? const Color(0xFF2D6A4F) : const Color(0xFFD00000),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isHealthy ? Icons.eco_outlined : Icons.warning_amber_rounded,
                              size: 16,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              isHealthy ? 'Healthy' : 'Infected',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 24),

                  // ─── Details Section ────────────────────────
                  if (!isHealthy) ...[
                    // Deskripsi & Penyebab
                    if (deskripsiPenyebab != '-') ...[
                      Text(
                        'Deskripsi & Penyebab',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        deskripsiPenyebab,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w400,
                          height: 1.5,
                          color: Colors.black87.withValues(alpha: 0.8),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Penanganan
                    Text(
                      'Cara Penanganan',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      penanganan,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                        height: 1.5,
                        color: Colors.black87.withValues(alpha: 0.8),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Zat Aktif
                    Text(
                      'Zat Aktif',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      zatAktif,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                        height: 1.5,
                        color: Colors.black87.withValues(alpha: 0.8),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Rekomendasi Obat
                    if (rekomendasiObat.isNotEmpty) ...[
                      Text(
                        'Rekomendasi Obat (Toko)',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ...rekomendasiObat.map(
                        (obat) => Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('• ',
                                  style: TextStyle(
                                      color: Color(0xFF2D6A4F), fontSize: 16)),
                              Expanded(
                                child: Text(
                                  obat,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 14,
                                    color: Colors.black87.withValues(alpha: 0.8),
                                    height: 1.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ] else ...[
                    // Sehat
                    Text(
                      'Kondisi Tanaman',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Tanaman ini terlihat sehat dan tidak menunjukkan gejala penyakit atau serangan hama yang signifikan. Lanjutkan perawatan rutin.',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                        height: 1.5,
                        color: Colors.black87.withValues(alpha: 0.8),
                      ),
                    ),
                  ],

                  const SizedBox(height: 32),

                  // ─── Action Buttons ──────────────────────────────
                  Row(
                    children: [
                      Expanded(
                        flex: 1,
                        child: SizedBox(
                          height: 54,
                          child: TextButton.icon(
                            onPressed: onRetake,
                            icon: const Icon(Icons.refresh, size: 20, color: Colors.black87),
                            label: Text(
                              'Retake',
                              style: GoogleFonts.plusJakartaSans(
                                fontWeight: FontWeight.w600,
                                fontSize: 15,
                                color: Colors.black87,
                              ),
                            ),
                            style: TextButton.styleFrom(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: SizedBox(
                          height: 54,
                          child: ElevatedButton.icon(
                            onPressed: () {},
                            icon: const Icon(Icons.save_outlined, size: 20),
                            label: Text(
                              'Log to Field',
                              style: GoogleFonts.plusJakartaSans(
                                fontWeight: FontWeight.w600,
                                fontSize: 15,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF1B4332), // Dark green
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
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
        ],
      ),
    );
  }
}

// ─── Stat Box ─────────────────────────────────────────────────────────
// ignore: unused_element
class _StatBox extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color valueColor;

  const _StatBox({
    required this.icon,
    required this.label,
    required this.value,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: Colors.black54),
              const SizedBox(width: 6),
              Text(
                label,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Colors.black54,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: valueColor,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
