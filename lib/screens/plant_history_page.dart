import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/app_theme.dart';
import 'plant_detail.dart';

class PlantHistoryPage extends StatelessWidget {
  const PlantHistoryPage({super.key});

  Stream<QuerySnapshot> _completedPlantsStream(String uid) {
    return FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('plants')
        .where('status', isEqualTo: 'completed')
        .snapshots();
  }

  DateTime _parseDateTime(dynamic value) {
    if (value == null) return DateTime.fromMillisecondsSinceEpoch(0);
    if (value is Timestamp) {
      return value.toDate();
    }
    if (value is DateTime) {
      return value;
    }
    try {
      return DateTime.parse(value.toString());
    } catch (_) {
      return DateTime.fromMillisecondsSinceEpoch(0);
    }
  }

  String _formatDate(dynamic value) {
    if (value == null) return '-';
    if (value is Timestamp) {
      final date = value.toDate();
      return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    }
    if (value is DateTime) {
      return '${value.year}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
    }
    try {
      final date = DateTime.parse(value.toString());
      return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    } catch (_) {
      return '-';
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return Scaffold(
        backgroundColor: AppTheme.background,
        appBar: AppBar(
          title: const Text('Riwayat Tanam'),
          backgroundColor: AppTheme.surface,
        ),
        body: Center(
          child: Text(
            'Silakan login untuk melihat riwayat tanam Anda.',
            style: GoogleFonts.plusJakartaSans(color: AppTheme.onSurface),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Riwayat Tanam'),
        backgroundColor: AppTheme.surface,
        elevation: 0,
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: _completedPlantsStream(user.uid),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: AppTheme.primary));
          }
          if (snapshot.hasError) {
            return Center(
              child: Text(
                'Gagal memuat riwayat tanam: ${snapshot.error}',
                style: GoogleFonts.plusJakartaSans(color: AppTheme.onSurface),
                textAlign: TextAlign.center,
              ),
            );
          }

          final docs = List<QueryDocumentSnapshot>.from(snapshot.data?.docs ?? []);
          docs.sort((a, b) {
            final aDate = _parseDateTime((a.data() as Map<String, dynamic>)['completed_at']);
            final bDate = _parseDateTime((b.data() as Map<String, dynamic>)['completed_at']);
            return bDate.compareTo(aDate);
          });

          if (docs.isEmpty) {
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.history, size: 72, color: AppTheme.primary.withValues(alpha: 0.2)),
                  const SizedBox(height: 20),
                  Text(
                    'Belum ada tanaman yang selesai.',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.onSurface,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Tanaman yang selesai akan otomatis muncul di sini sebagai Riwayat Tanam Anda.',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      color: AppTheme.onSurfaceVariant,
                      height: 1.6,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
            itemBuilder: (context, index) {
              final data = docs[index].data() as Map<String, dynamic>;
              final completedAt = data['completed_at'];
              final label = data['label'] as String? ?? 'Tanaman';
              final subtitle = data['scientific_name'] as String? ?? '';
              final farmerName = data['farmer_name'] as String? ?? '-';
              final yieldSummary = data['estimated_yield_summary'] as String? ?? '-';

              return InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () {
                  Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => PlantDetailPage(plantId: docs[index].id, plant: data),
                  ));
                },
                child: Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppTheme.surfaceVariant),
                  ),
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
                            child: const Icon(Icons.history, color: AppTheme.primary),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(label, style: GoogleFonts.plusJakartaSans(fontSize: 17, fontWeight: FontWeight.w700, color: AppTheme.onSurface)),
                                const SizedBox(height: 4),
                                Text(subtitle, style: GoogleFonts.plusJakartaSans(fontSize: 13, color: AppTheme.onSurfaceVariant)),
                                const SizedBox(height: 6),
                                Text('Petani: $farmerName', style: GoogleFonts.plusJakartaSans(fontSize: 12, color: AppTheme.onSurfaceVariant)),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Panen: ${_formatDate(completedAt)}', style: GoogleFonts.plusJakartaSans(fontSize: 13, color: AppTheme.onSurfaceVariant)),
                          Text(yieldSummary, style: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.primary)),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
            separatorBuilder: (_, __) => const SizedBox(height: 14),
            itemCount: docs.length,
          );
        },
      ),
    );
  }
}
