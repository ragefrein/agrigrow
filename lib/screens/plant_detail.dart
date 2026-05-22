import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

class PlantDetailPage extends StatefulWidget {
  final String plantId;
  final Map<String, dynamic> plant;

  const PlantDetailPage({super.key, required this.plantId, required this.plant});

  @override
  State<PlantDetailPage> createState() => _PlantDetailPageState();
}

class _PlantDetailPageState extends State<PlantDetailPage> {
  final ApiService _apiService = ApiService();
  final TextEditingController _activityController = TextEditingController();
  final TextEditingController _farmerNameController = TextEditingController();
  final TextEditingController _landAreaController = TextEditingController();

  late Map<String, dynamic> _plantData;
  DateTime _activityDate = DateTime.now();
  String _activityMessage = '';
  bool _isSavingActivity = false;

  @override
  void initState() {
    super.initState();
    _plantData = Map<String, dynamic>.from(widget.plant);
  }

  DateTime _parsePlantDate(dynamic value) {
    if (value is DateTime) return value;
    if (value is Timestamp) return value.toDate();
    if (value is String) {
      try {
        return DateTime.parse(value);
      } catch (_) {
        return DateTime.now();
      }
    }
    return DateTime.now();
  }

  String _formatDate(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  double _phaseProgress(Map<String, dynamic> phase) {
    try {
      final start = DateTime.parse(phase['start_date'] as String);
      final end = DateTime.parse(phase['end_date'] as String);
      final today = DateTime.now();
      final total = end.difference(start).inDays + 1;
      final done = (today.difference(start).inDays).clamp(0, total);
      if (total <= 0) return 0.0;
      return (done / total).toDouble().clamp(0.0, 1.0);
    } catch (_) {
      return 0.0;
    }
  }

  Stream<QuerySnapshot> _activityLogsStream() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return const Stream<QuerySnapshot>.empty();
    }

    return FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('plants')
        .doc(widget.plantId)
        .collection('activity_logs')
        .orderBy('created_at', descending: true)
        .snapshots();
  }

  Future<void> _pickActivityDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _activityDate,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) {
      setState(() {
        _activityDate = picked;
      });
    }
  }

  Future<void> _saveActivity() async {
    final activityText = _activityController.text.trim();
    if (activityText.isEmpty) {
      setState(() {
        _activityMessage = 'Tulis kegiatan yang dilakukan terlebih dahulu.';
      });
      return;
    }

    setState(() {
      _isSavingActivity = true;
      _activityMessage = 'Menyimpan catatan...';
    });

    final response = await _apiService.addActivityLog(
      plantId: widget.plantId,
      date: _activityDate,
      activity: activityText,
    );

    setState(() {
      _isSavingActivity = false;
    });

    if (response != null) {
      _activityController.clear();
      setState(() {
        _activityMessage = 'Catatan aktivitas berhasil disimpan.';
      });
    } else {
      setState(() {
        _activityMessage = 'Gagal menyimpan catatan aktivitas. Coba lagi.';
      });
    }
  }

  Future<void> _deletePlant() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Hapus Tanaman'),
          content: const Text('Apakah Anda yakin ingin menghapus data tanaman ini?'),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Batal')),
            TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Hapus')),
          ],
        );
      },
    );

    if (confirm != true) return;
    final success = await _apiService.deletePlantEntry(plantId: widget.plantId);
    if (success) {
      if (mounted) {
        Navigator.of(context).pop();
      }
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal menghapus tanaman. Coba lagi.')),
        );
      }
    }
  }

  Future<void> _showEditPlantModal() async {
    _farmerNameController.text = _plantData['farmer_name'] as String? ?? '';
    _landAreaController.text = (_plantData['land_area_m2']?.toString() ?? '');
    DateTime plantingDate = _parsePlantDate(_plantData['planted_at']);
    String plantType = _plantData['plant_type'] as String? ?? '';
    double latitude = (_plantData['latitude'] as num?)?.toDouble() ?? 0.0;
    double longitude = (_plantData['longitude'] as num?)?.toDouble() ?? 0.0;
    double elevation = (_plantData['elevation'] as num?)?.toDouble() ?? 0.0;
    bool isSubmitting = false;
    String message = '';

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            Future<void> submitUpdate() async {
              final farmerName = _farmerNameController.text.trim();
              final landAreaText = _landAreaController.text.trim();
              final landArea = double.tryParse(landAreaText.replaceAll(',', '.'));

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

              setModalState(() {
                isSubmitting = true;
                message = 'Menyimpan perubahan...';
              });

              final response = await _apiService.updatePlantEntry(
                plantId: widget.plantId,
                plantType: plantType,
                plantingDate: plantingDate.toIso8601String().split('T').first,
                latitude: latitude,
                longitude: longitude,
                elevation: elevation,
                farmerName: farmerName,
                landArea: landArea,
              );

              setModalState(() {
                isSubmitting = false;
              });

              if (response != null) {
                setState(() {
                  _plantData.addAll(response);
                });
                if (mounted) Navigator.of(this.context).pop();
              } else {
                setModalState(() {
                  message = 'Gagal menyimpan perubahan. Coba lagi.';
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
                        'Edit Data Tanaman',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.onBackground,
                        ),
                      ),
                      const SizedBox(height: 18),
                      TextField(
                        controller: _farmerNameController,
                        decoration: InputDecoration(
                          labelText: 'Nama Petani / Kelompok Tani',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
                          filled: true,
                          fillColor: AppTheme.surfaceContainerLow,
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _landAreaController,
                        keyboardType: TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(
                          labelText: 'Luas Lahan (m²)',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
                          filled: true,
                          fillColor: AppTheme.surfaceContainerLow,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'Jenis tanaman: ${_plantData['label'] as String? ?? 'Tanaman'}',
                        style: GoogleFonts.plusJakartaSans(fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 14),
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
                      const SizedBox(height: 12),
                      Text(
                        'Lokasi saat ini tidak bisa diubah di layar ini. Hubungi admin jika ingin memperbarui lokasi atau jenis tanaman.',
                        style: GoogleFonts.plusJakartaSans(fontSize: 13, color: AppTheme.onSurfaceVariant, height: 1.6),
                      ),
                      if (message.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Text(
                          message,
                          style: GoogleFonts.plusJakartaSans(fontSize: 13, color: AppTheme.tertiary),
                        ),
                      ],
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: isSubmitting ? null : submitUpdate,
                        child: Text(
                          isSubmitting ? 'Menyimpan...' : 'Simpan Perubahan',
                          style: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.w700),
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

  Widget _buildActivityTab() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Aktivitas Terbaru',
                style: GoogleFonts.plusJakartaSans(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.onSurface),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Riwayat',
                  style: GoogleFonts.plusJakartaSans(fontSize: 13, color: AppTheme.onSurfaceVariant, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: _activityLogsStream(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator(color: AppTheme.primary));
                }
                if (snapshot.hasError) {
                  return Center(
                    child: Text(
                      'Gagal memuat riwayat aktivitas: ${snapshot.error}',
                      style: GoogleFonts.plusJakartaSans(color: AppTheme.onSurface),
                      textAlign: TextAlign.center,
                    ),
                  );
                }

                final docs = snapshot.data?.docs ?? [];
                if (docs.isEmpty) {
                  return Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Icon(Icons.history, size: 52, color: AppTheme.primary),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'Belum ada catatan aktivitas.',
                        style: GoogleFonts.plusJakartaSans(fontSize: 18, fontWeight: FontWeight.w700, color: AppTheme.onSurface),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Tambahkan kegiatan terbaru untuk mencatat semua perawatan tanaman Anda.',
                        style: GoogleFonts.plusJakartaSans(fontSize: 14, color: AppTheme.onSurfaceVariant, height: 1.6),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  );
                }

                return ListView.separated(
                  itemCount: docs.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 14),
                  itemBuilder: (context, index) {
                    final data = docs[index].data() as Map<String, dynamic>;
                    final entryDate = _parsePlantDate(data['entry_date']);
                    final isLast = index == docs.length - 1;
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Column(
                          children: [
                            Container(
                              width: 12,
                              height: 12,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppTheme.primary,
                              ),
                            ),
                            if (!isLast)
                              Container(
                                width: 2,
                                height: 88,
                                margin: const EdgeInsets.only(top: 4),
                                color: AppTheme.surfaceVariant,
                              ),
                          ],
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppTheme.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: AppTheme.surfaceVariant),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.03),
                                  blurRadius: 18,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      _formatDate(entryDate),
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 13,
                                        color: AppTheme.onSurfaceVariant,
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: AppTheme.primary.withOpacity(0.12),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        'Catatan',
                                        style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.primary),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  data['activity'] as String? ?? '-',
                                  style: GoogleFonts.plusJakartaSans(fontSize: 15, color: AppTheme.onSurface, height: 1.5),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppTheme.surfaceVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tambahkan Catatan Aktivitas',
                  style: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.w700, color: AppTheme.onSurface),
                ),
                const SizedBox(height: 12),
                GestureDetector(
                  onTap: _pickActivityDate,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                    decoration: BoxDecoration(
                      color: AppTheme.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppTheme.surfaceVariant),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Tanggal: ${_formatDate(_activityDate)}',
                          style: GoogleFonts.plusJakartaSans(color: AppTheme.onSurface),
                        ),
                        const Icon(Icons.calendar_month, color: AppTheme.primary),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _activityController,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: 'Contoh: Menyemprotkan fungisida atau membersihkan gulma',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
                    filled: true,
                    fillColor: AppTheme.surface,
                  ),
                ),
                if (_activityMessage.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    _activityMessage,
                    style: GoogleFonts.plusJakartaSans(color: AppTheme.onSurfaceVariant),
                  ),
                ],
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: _isSavingActivity ? null : _saveActivity,
                  child: Text(
                    _isSavingActivity ? 'Menyimpan...' : 'Simpan Catatan',
                    style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimelineTab() {
    final plant = _plantData;
    final label = plant['label'] as String? ?? 'Tanaman';
    final scientific = plant['scientific_name'] as String? ?? '';
    final farmerName = plant['farmer_name'] as String? ?? '-';
    final landArea = plant['land_area_m2']?.toString() ?? '-';
    final yieldSummary = plant['estimated_yield_summary'] as String? ?? '-';
    final plantingDate = _parsePlantDate(plant['planted_at']);
    final elevation = plant['elevation']?.toString() ?? '-';
    final season = plant['season'] as String? ?? '-';
    final phases = (plant['phases'] as List<dynamic>?)?.cast<Map<String, dynamic>>() ?? [];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppTheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.03),
                blurRadius: 18,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: GoogleFonts.plusJakartaSans(fontSize: 22, fontWeight: FontWeight.w800, color: AppTheme.onSurface)),
                        const SizedBox(height: 6),
                        Text(scientific, style: GoogleFonts.plusJakartaSans(fontSize: 13, color: AppTheme.onSurfaceVariant)),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.primary.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(Icons.travel_explore, color: AppTheme.primary),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _buildInfoChip('Petani', farmerName),
                  _buildInfoChip('Panen', yieldSummary),
                  _buildInfoChip('Luas', '$landArea m²'),
                  _buildInfoChip('Musim', season),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  _buildInfoChip('Tanam', _formatDate(plantingDate)),
                  const SizedBox(width: 12),
                  _buildInfoChip('Elevasi', '${elevation} m'),
                ],
              ),
              if ((plant['yield_note'] as String? ?? '').isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  plant['yield_note'] as String,
                  style: GoogleFonts.plusJakartaSans(fontSize: 13, color: AppTheme.onSurfaceVariant, height: 1.6),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text('Fase Pertumbuhan', style: GoogleFonts.plusJakartaSans(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.onSurface)),
        const SizedBox(height: 10),
        ...phases.asMap().entries.map((entry) {
          final idx = entry.key;
          final phase = entry.value;
          final progress = _phaseProgress(phase);
          final progressLabel = progress >= 1.0
              ? 'Selesai'
              : progress > 0
                  ? 'Berlangsung'
                  : 'Akan Datang';
          return Container(
            margin: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: AppTheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.02),
                  blurRadius: 16,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 6,
                  margin: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
                  decoration: BoxDecoration(
                    color: AppTheme.primary,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                phase['name'] ?? 'Fase',
                                style: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.w800, color: AppTheme.onSurface),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: AppTheme.primary.withOpacity(0.14),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                progressLabel,
                                style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.primary),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text('${phase['start_day']}-${phase['end_day']} hari', style: GoogleFonts.plusJakartaSans(color: AppTheme.onSurfaceVariant, fontSize: 13)),
                        const SizedBox(height: 6),
                        Text(
                          '${_formatDate(DateTime.parse(phase['start_date'] as String))} → ${_formatDate(DateTime.parse(phase['end_date'] as String))}',
                          style: GoogleFonts.plusJakartaSans(color: AppTheme.onSurfaceVariant, fontSize: 13),
                        ),
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: LinearProgressIndicator(
                            value: progress,
                            backgroundColor: AppTheme.surfaceContainerHighest,
                            color: AppTheme.primary,
                            minHeight: 10,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text('Instruksi', style: GoogleFonts.plusJakartaSans(fontSize: 14, fontWeight: FontWeight.w700, color: AppTheme.onSurface)),
                        const SizedBox(height: 8),
                        Text(phase['instruction'] ?? '-', style: GoogleFonts.plusJakartaSans(color: AppTheme.onSurfaceVariant, height: 1.6)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        }).toList(),
        const SizedBox(height: 24),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final label = _plantData['label'] as String? ?? 'Detail Tanaman';
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: AppTheme.surface,
          elevation: 0,
          centerTitle: true,
          title: Text(label, style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700)),
          actions: [
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert, color: AppTheme.onSurface),
              onSelected: (value) {
                if (value == 'edit') {
                  _showEditPlantModal();
                } else if (value == 'delete') {
                  _deletePlant();
                }
              },
              itemBuilder: (context) => [
                const PopupMenuItem(value: 'edit', child: Text('Edit Tanaman')),
                const PopupMenuItem(value: 'delete', child: Text('Hapus Tanaman')),
              ],
            ),
          ],
          bottom: TabBar(
            tabs: [
              Tab(text: 'Timeline'),
              Tab(text: 'Aktivitas'),
            ],
            indicatorColor: AppTheme.primary,
            labelColor: AppTheme.primary,
            unselectedLabelColor: AppTheme.onSurfaceVariant,
          ),
        ),
        backgroundColor: AppTheme.background,
        body: TabBarView(
          children: [
            _buildTimelineTab(),
            _buildActivityTab(),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoChip(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppTheme.surfaceVariant),
      ),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$label: ',
              style: GoogleFonts.plusJakartaSans(fontSize: 12, color: AppTheme.onSurfaceVariant),
            ),
            TextSpan(
              text: value,
              style: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.onSurface),
            ),
          ],
        ),
      ),
    );
  }

  Widget _smallInfo(String label, String value) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: GoogleFonts.plusJakartaSans(fontSize: 11, color: AppTheme.onSurfaceVariant)),
          const SizedBox(height: 4),
          Text(value, style: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.onSurface)),
        ],
      ),
    );
  }
}
