import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import 'plant_detail.dart';
const List<Map<String, dynamic>> plantOptions = [
  {
    'key': 'padi',
    'label': 'Padi Sawah',
    'subtitle': 'Oryza sativa',
    'icon': Icons.grass,
    'color': Color(0xFF2D6A4F),
  },
  {
    'key': 'jagung',
    'label': 'Jagung',
    'subtitle': 'Zea mays',
    'icon': Icons.grain,
    'color': Color(0xFF5C6400),
  },
  {
    'key': 'cabai',
    'label': 'Cabai Merah Besar',
    'subtitle': 'Capsicum annuum',
    'icon': Icons.local_florist,
    'color': Color(0xFF9B2226),
  },
  {
    'key': 'kentang',
    'label': 'Kentang',
    'subtitle': 'Solanum tuberosum',
    'icon': Icons.eco,
    'color': Color(0xFF3A5A40),
  },
  {
    'key': 'bawang_merah',
    'label': 'Bawang Merah',
    'subtitle': 'Allium cepa',
    'icon': Icons.spa,
    'color': Color(0xFFB5838D),
  },
  {
    'key': 'tomat',
    'label': 'Tomat',
    'subtitle': 'Solanum lycopersicum',
    'icon': Icons.local_florist,
    'color': Color(0xFFBB4430),
  },
];

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final ApiService _apiService = ApiService();

  Future<void> _showAddPlantModal(int activePlantCount) async {
    final isPremium = await _apiService.isPremium();
    if (!isPremium && activePlantCount >= freePlantLimit) {
      final purchased = await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const PaywallScreen()),
      );
      if (purchased != true) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Upgrade ke premium untuk menambah lebih dari 2 tanaman.'),
              backgroundColor: Colors.orange,
            ),
          );
        }
        return;
      }
    }

    final farmerNameController = TextEditingController();
    final landAreaController = TextEditingController();
    String? selectedPlant;
    DateTime plantingDate = DateTime.now();
    double? latitude;
    double? longitude;
    double? elevation;
    bool isLoadingLocation = false;
    bool isSubmitting = false;
    String message = '';

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            Future<void> captureLocation() async {
              setModalState(() {
                isLoadingLocation = true;
                message = 'Mengambil lokasi...';
              });

              try {
                final serviceEnabled = await Geolocator.isLocationServiceEnabled();
                if (!serviceEnabled) {
                  setModalState(() {
                    message = 'Layanan GPS tidak aktif. Nyalakan lokasi perangkat terlebih dahulu.';
                    isLoadingLocation = false;
                  });
                  return;
                }

                var permission = await Geolocator.checkPermission();
                if (permission == LocationPermission.denied) {
                  permission = await Geolocator.requestPermission();
                }
                if (permission == LocationPermission.deniedForever || permission == LocationPermission.denied) {
                  setModalState(() {
                    message = 'Aplikasi membutuhkan izin lokasi untuk menangkap koordinat.';
                    isLoadingLocation = false;
                  });
                  return;
                }

                final lastPosition = await Geolocator.getLastKnownPosition();
                if (lastPosition != null) {
                  final timestamp = lastPosition.timestamp;
                  if (timestamp != null && DateTime.now().difference(timestamp).inMinutes <= 5) {
                    setModalState(() {
                      latitude = lastPosition.latitude;
                      longitude = lastPosition.longitude;
                      elevation = lastPosition.altitude;
                      message = 'Lokasi terakhir berhasil digunakan.';
                      isLoadingLocation = false;
                    });
                    return;
                  }
                }

                final currentPosition = await Geolocator.getCurrentPosition(
                  desiredAccuracy: LocationAccuracy.medium,
                  timeLimit: const Duration(seconds: 10),
                );

                setModalState(() {
                  latitude = currentPosition.latitude;
                  longitude = currentPosition.longitude;
                  elevation = currentPosition.altitude;
                  message = 'Lokasi berhasil diambil.';
                  isLoadingLocation = false;
                });
              } catch (e) {
                setModalState(() {
                  message = 'Gagal mengambil lokasi: $e';
                  isLoadingLocation = false;
                });
              }
            }

            Future<void> submitPlant() async {
              final farmerName = farmerNameController.text.trim();
              final landAreaText = landAreaController.text.trim();
              final landArea = double.tryParse(landAreaText.replaceAll(',', '.'));

              if (selectedPlant == null) {
                setModalState(() {
                  message = 'Pilih jenis tanaman terlebih dahulu.';
                });
                return;
              }
              if (farmerName.isEmpty) {
                setModalState(() {
                  message = 'Nama petani / kelompok tani wajib diisi.';
                });
                return;
              }
              if (landArea == null || landArea <= 0) {
                setModalState(() {
                  message = 'Masukkan luas lahan valid dalam meter persegi.';
                });
                return;
              }
              if (latitude == null || longitude == null || elevation == null) {
                setModalState(() {
                  message = 'Ambil lokasi terlebih dahulu.';
                });
                return;
              }

              setModalState(() {
                isSubmitting = true;
                message = 'Menyimpan jadwal tanaman...';
              });

              final response = await _apiService.createPlantEntry(
                plantType: selectedPlant!,
                plantingDate: plantingDate.toIso8601String().split('T').first,
                latitude: latitude!,
                longitude: longitude!,
                elevation: elevation!,
                farmerName: farmerName,
                landArea: landArea,
              );

              setModalState(() {
                isSubmitting = false;
              });

              if (response != null) {
                if (mounted) Navigator.of(this.context).pop();
              } else {
                setModalState(() {
                  message = 'Gagal menyimpan jadwal tanaman, coba lagi.';
                });
              }
            }

            return DraggableScrollableSheet(
              expand: false,
              builder: (context, scrollController) {
                return Container(
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
                  child: ListView(
                    controller: scrollController,
                    children: [
                      Container(
                        width: 60,
                        height: 6,
                        margin: const EdgeInsets.only(bottom: 18),
                        decoration: BoxDecoration(
                          color: AppTheme.outlineVariant,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      Text(
                        'Tambah Tanaman Baru',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.onBackground,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'Pilih jenis tanaman dan isi data lokasi serta tanggal tanam. Backend akan menghitung fase pertumbuhan otomatis berdasarkan kondisi lapangan.',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          color: AppTheme.onSurfaceVariant,
                          height: 1.6,
                        ),
                      ),
                      const SizedBox(height: 20),
                      TextField(
                        controller: farmerNameController,
                        decoration: InputDecoration(
                          labelText: 'Nama Petani / Kelompok Tani',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
                          filled: true,
                          fillColor: AppTheme.surfaceContainerLow,
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: landAreaController,
                        keyboardType: TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(
                          labelText: 'Luas Lahan (m²)',
                          hintText: 'Contoh: 2000',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
                          filled: true,
                          fillColor: AppTheme.surfaceContainerLow,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: plantOptions.map((option) {
                          final selected = selectedPlant == option['key'];
                          return ChoiceChip(
                            label: Text(option['label']),
                            selected: selected,
                            selectedColor: option['color'].withValues(alpha: 0.15),
                            labelStyle: GoogleFonts.plusJakartaSans(
                              color: selected ? option['color'] : AppTheme.onSurface,
                              fontWeight: FontWeight.w600,
                            ),
                            backgroundColor: AppTheme.surfaceContainerLow,
                            onSelected: (_) {
                              setModalState(() {
                                selectedPlant = option['key'];
                              });
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 18),
                      GestureDetector(
                        onTap: () async {
                          final pickedDate = await showDatePicker(
                            context: context,
                            initialDate: plantingDate,
                            firstDate: DateTime.now().subtract(const Duration(days: 365)),
                            lastDate: DateTime.now().add(const Duration(days: 365)),
                          );
                          if (pickedDate != null) {
                            setModalState(() {
                              plantingDate = pickedDate;
                            });
                          }
                        },
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
                          decoration: BoxDecoration(
                            color: AppTheme.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppTheme.outlineVariant),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Tanggal Tanam: ${_formatDate(plantingDate)}',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.onSurface,
                                ),
                              ),
                              const Icon(Icons.calendar_month, color: AppTheme.primary),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'Lokasi Tanah',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.onBackground,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Tangkap koordinat GPS untuk menandai lokasi lahan dan lihat pratinjau peta secara langsung.',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          color: AppTheme.onSurfaceVariant,
                          height: 1.6,
                        ),
                      ),
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: isLoadingLocation ? null : captureLocation,
                        icon: const Icon(Icons.gps_fixed),
                        label: Text(isLoadingLocation ? 'Mengambil...' : 'Ambil Lokasi'),
                      ),
                      const SizedBox(height: 14),
                      Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceContainerLowest,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: AppTheme.surfaceVariant),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ClipRRect(
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                              child: Container(
                                height: 180,
                                color: AppTheme.surface,
                                child: latitude != null && longitude != null
                                    ? GestureDetector(
                                        onTap: () => _launchMap(latitude!, longitude!),
                                        child: Stack(
                                          fit: StackFit.expand,
                                          children: [
                                            Image.network(
                                              'https://staticmap.openstreetmap.de/staticmap.php?center=$latitude,$longitude&zoom=16&size=400x200&markers=$latitude,$longitude,red-pushpin',
                                              fit: BoxFit.cover,
                                              errorBuilder: (context, error, stackTrace) => Center(
                                                child: Text(
                                                  'Tidak dapat memuat peta.\nKetuk untuk buka di aplikasi peta.',
                                                  textAlign: TextAlign.center,
                                                  style: GoogleFonts.plusJakartaSans(color: AppTheme.onSurfaceVariant),
                                                ),
                                              ),
                                            ),
                                            Container(
                                              decoration: BoxDecoration(
                                                gradient: LinearGradient(
                                                  colors: [
                                                    Colors.transparent,
                                                    Colors.black.withOpacity(0.2),
                                                  ],
                                                  begin: Alignment.topCenter,
                                                  end: Alignment.bottomCenter,
                                                ),
                                              ),
                                            ),
                                            const Align(
                                              alignment: Alignment.topRight,
                                              child: Padding(
                                                padding: EdgeInsets.all(12),
                                                child: Icon(Icons.open_in_new, color: Colors.white, size: 20),
                                              ),
                                            ),
                                          ],
                                        ),
                                      )
                                    : Center(
                                        child: Padding(
                                          padding: const EdgeInsets.all(14),
                                          child: Text(
                                            'Peta akan ditampilkan setelah lokasi berhasil diambil.',
                                            textAlign: TextAlign.center,
                                            style: GoogleFonts.plusJakartaSans(color: AppTheme.onSurfaceVariant),
                                          ),
                                        ),
                                      ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          latitude != null ? 'Lat: ${latitude!.toStringAsFixed(6)}' : 'Lat: -',
                                          style: GoogleFonts.plusJakartaSans(fontSize: 14, color: AppTheme.onSurface),
                                        ),
                                      ),
                                      Expanded(
                                        child: Text(
                                          longitude != null ? 'Lon: ${longitude!.toStringAsFixed(6)}' : 'Lon: -',
                                          style: GoogleFonts.plusJakartaSans(fontSize: 14, color: AppTheme.onSurface),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    elevation != null ? 'Elevasi: ${elevation!.toStringAsFixed(1)} m' : 'Elevasi: -',
                                    style: GoogleFonts.plusJakartaSans(fontSize: 14, color: AppTheme.onSurface),
                                  ),
                                  if (latitude != null && longitude != null) ...[
                                    const SizedBox(height: 12),
                                    OutlinedButton.icon(
                                      onPressed: () => _launchMap(latitude!, longitude!),
                                      icon: const Icon(Icons.map),
                                      label: const Text('Buka Peta'),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (message.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Text(
                          message,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13,
                            color: AppTheme.tertiary,
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: isSubmitting ? null : submitPlant,
                        child: Text(
                          isSubmitting ? 'Menyimpan...' : 'Simpan Jadwal',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  String _formatDate(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, "0")}-${date.day.toString().padLeft(2, "0")}';
  }

  Future<void> _launchMap(double latitude, double longitude) async {
    final geoUrl = Uri.parse('geo:$latitude,$longitude?q=$latitude,$longitude');
    final webUrl = Uri.parse('https://www.google.com/maps/search/?api=1&query=$latitude,$longitude');

    try {
      if (await launchUrl(geoUrl, mode: LaunchMode.externalApplication)) {
        return;
      }
      if (await launchUrl(webUrl, mode: LaunchMode.platformDefault)) {
        return;
      }
    } catch (e) {
      debugPrint('Gagal membuka peta: $e');
    }

    debugPrint('Tidak dapat membuka peta: $webUrl');
  }

  bool _plantIsCompleted(List<dynamic> phases) {
    if (phases.isEmpty) return false;
    try {
      final lastEnd = DateTime.parse(phases.last['end_date'] as String);
      return DateTime.now().isAfter(lastEnd);
    } catch (_) {
      return false;
    }
  }

  bool _isSyncingCompletion = false;

  Future<void> _syncCompletedPlants(List<QueryDocumentSnapshot> docs) async {
    if (_isSyncingCompletion) return;
    _isSyncingCompletion = true;
    try {
      for (final doc in docs) {
        final data = doc.data() as Map<String, dynamic>;
        final status = data['status'] as String?;
        if (status == 'completed') continue;
        final phases = data['phases'] as List<dynamic>? ?? [];
        if (_plantIsCompleted(phases)) {
          await doc.reference.update({
            'status': 'completed',
            'completed_at': DateTime.now(),
          });
        }
      }
    } catch (e) {
      debugPrint('Failed syncing completed plants: $e');
    } finally {
      _isSyncingCompletion = false;
    }
  }

  String _phaseStatus(List<dynamic> phases) {
    if (phases.isEmpty) return 'Belum ada fase';
    final today = DateTime.now();
    for (final phase in phases) {
      final start = DateTime.parse(phase['start_date'] as String);
      final end = DateTime.parse(phase['end_date'] as String);
      if (today.isBefore(start)) return 'Fase berikutnya: ${phase['name']}';
      if (!today.isAfter(end)) return 'Fase saat ini: ${phase['name']}';
    }
    return 'Selesai / Panen';
  }

  double _phaseProgress(List<dynamic> phases) {
    if (phases.isEmpty) return 0;
    final today = DateTime.now();
    final int totalDays = (phases.last['end_day'] as int);
    final firstDate = DateTime.parse(phases.first['start_date'] as String);
    final daysSinceStart = today.difference(firstDate).inDays.clamp(0, totalDays);
    if (totalDays <= 0) return 0;
    return daysSinceStart / totalDays;
  }

  Stream<QuerySnapshot> _plantsStream(String uid) {
    return FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('plants')
        .orderBy('created_at', descending: true)
        .snapshots();
  }
  Widget _buildPlantCard(QueryDocumentSnapshot plantDoc) {
    final data = plantDoc.data() as Map<String, dynamic>;
    final label = data['label'] as String? ?? 'Tanaman';
    final subtitle = data['scientific_name'] as String? ?? '';
    final farmerName = data['farmer_name'] as String? ?? '-';
    final yieldSummary = data['estimated_yield_summary'] as String? ?? '-';
    final plantingDate = (data['planted_at'] as Timestamp).toDate();
    final season = data['season'] as String? ?? '-';
    final elevation = (data['elevation'] is num) ? (data['elevation'] as num).toDouble() : 0.0;
    final phases = data['phases'] as List<dynamic>? ?? [];
    final phaseStatus = _phaseStatus(phases);
    final progress = _phaseProgress(phases);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: () {
          Navigator.of(context).push(MaterialPageRoute(builder: (_) => PlantDetailPage(plantId: plantDoc.id, plant: data)));
        },
        child: Container(
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppTheme.surfaceVariant),
            boxShadow: [
              BoxShadow(
                color: AppTheme.primary.withValues(alpha: 0.06),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppTheme.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        plantOptions.firstWhere(
                          (option) => option['key'] == data['plant_type'],
                          orElse: () => plantOptions.first,
                        )['icon'] as IconData,
                        color: AppTheme.primary,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            subtitle,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 13,
                              color: AppTheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Petani: $farmerName',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              color: AppTheme.onSurfaceVariant,
                            ),
                          ),
                          if (yieldSummary.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              'Estimasi panen: $yieldSummary',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12,
                                color: AppTheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  phaseStatus,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primary,
                  ),
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 10,
                    backgroundColor: AppTheme.surfaceContainerLow,
                    color: AppTheme.primary,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _buildInfoTile('Tanam', _formatDate(plantingDate)),
                    _buildInfoTile('Musim', season),
                    _buildInfoTile('Elevasi', '${elevation.toStringAsFixed(0)} m'),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInfoTile(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 12,
            color: AppTheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: AppTheme.onSurface,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    int activePlantCount = 0;
    if (user == null) {
      return Scaffold(
        backgroundColor: AppTheme.background,
        body: Center(
          child: Text(
            'Silakan login untuk melihat jadwal tanaman Anda.',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 16,
              color: AppTheme.onSurface,
            ),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.surface,
        elevation: 0,
        centerTitle: true,
        title: Text(
          'Agri Grow',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: AppTheme.primary,
          ),
        ),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: _plantsStream(user.uid),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: AppTheme.primary));
          }

          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Text(
                  'Terjadi kesalahan saat memuat data tanaman: ${snapshot.error}',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    color: AppTheme.onSurface,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          final docs = snapshot.data?.docs ?? [];
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _syncCompletedPlants(docs);
          });

          final activeDocs = docs.where((doc) {
            final data = doc.data() as Map<String, dynamic>;
            final status = data['status'] as String?;
            return status == null || status == 'active';
          }).toList();
          activePlantCount = activeDocs.length;

          if (activeDocs.isEmpty) {
            final bool hasAnyPlant = docs.isNotEmpty;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.agriculture, size: 72, color: AppTheme.primary.withValues(alpha: 0.15)),
                  const SizedBox(height: 20),
                  Text(
                    hasAnyPlant ? 'Tidak ada tanaman aktif saat ini.' : 'Belum ada tanaman yang disimpan.',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.onSurface,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    hasAnyPlant
                        ? 'Tanaman selesai otomatis akan dipindahkan ke Riwayat Tanam di profil Anda.'
                        : 'Tambahkan tanaman baru untuk memulai jadwal pertumbuhan Anda.',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      color: AppTheme.onSurfaceVariant,
                      height: 1.6,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    onPressed: () => _showAddPlantModal(activeDocs.length),
                    icon: const Icon(Icons.add),
                    label: const Text('Tambah Tanaman'),
                  ),
                ],
              ),
            );
          }

          return ListView(
            padding: const EdgeInsets.only(top: 16, bottom: 140),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Text(
                  'Tanaman Anda',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.onSurface,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Text(
                  'Kelola semua tanaman aktif Anda di bawah. Tambah cepat dan lihat detail hanya dengan satu ketukan.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    color: AppTheme.onSurfaceVariant,
                    height: 1.6,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              ...activeDocs.map(_buildPlantCard),
            ],
          );
        },
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 110),
        child: FloatingActionButton.extended(
          onPressed: () => _showAddPlantModal(activePlantCount),
          icon: const Icon(Icons.add),
          label: const Text('Tambah Tanaman'),
          backgroundColor: AppTheme.primary,
          elevation: 12,
        ),
      ),
    );
  }
}
