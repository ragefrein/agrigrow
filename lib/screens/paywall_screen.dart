import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

class PaywallScreen extends StatefulWidget {
  const PaywallScreen({super.key});

  @override
  State<PaywallScreen> createState() => _PaywallScreenState();
}

class _PaywallScreenState extends State<PaywallScreen> with WidgetsBindingObserver {
  final ApiService _apiService = ApiService();
  bool _isPurchasing = false;
  bool _isCheckingPayment = false;
  String? _pendingDokuOrderId;
  int _selectedIndex = 1; // Default to yearly (best value)

  final List<Map<String, dynamic>> _plans = [
    {
      'title': 'Bulanan',
      'subtitle': 'Scan tak terbatas selama 1 bulan',
      'price': 'Rp 15.000',
      'period': '/ bulan',
      'badge': null,
    },
    {
      'title': 'Tahunan',
      'subtitle': 'Scan tak terbatas selama 1 tahun',
      'price': 'Rp 150.000',
      'period': '/ tahun',
      'badge': 'Hemat 17%',
    },
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed && _pendingDokuOrderId != null) {
      _verifyDokuOrder();
    }
  }

  Future<void> _purchaseWithDoku() async {
    setState(() {
      _isPurchasing = true;
      _pendingDokuOrderId = null;
    });

    final plan = _selectedIndex == 0 ? 'monthly' : 'yearly';
    final payment = await _apiService.createDokuPayment(plan);
    setState(() => _isPurchasing = false);

    if (payment == null || payment['payment_url'] == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Gagal membuat pembayaran DOKU. Coba lagi.'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    _pendingDokuOrderId = payment['order_id']?.toString();
    final paymentUrl = payment['payment_url'].toString();
    final uri = Uri.tryParse(paymentUrl);

    if (uri == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('URL pembayaran tidak valid.'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Gagal membuka halaman pembayaran. Pastikan browser tersedia di emulator.'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Halaman DOKU dibuka. Selesaikan pembayaran dan kembali ke aplikasi.'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  Future<void> _verifyDokuOrder() async {
    if (_pendingDokuOrderId == null || _isCheckingPayment) return;

    setState(() => _isCheckingPayment = true);
    final paid = await _apiService.verifyDokuPayment(_pendingDokuOrderId!);
    setState(() => _isCheckingPayment = false);

    if (paid) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Pembayaran berhasil! Premium aktif.'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.of(context).pop(true);
      }
      return;
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pembayaran belum terkonfirmasi, coba lagi setelah beberapa detik.'),
          backgroundColor: Colors.orange,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D3D2A),
      body: Stack(
        children: [
          // Background decorations
          Positioned(
            top: -80,
            right: -80,
            child: Container(
              width: 250,
              height: 250,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppTheme.primary.withOpacity(0.3),
              ),
            ),
          ),
          Positioned(
            bottom: -50,
            left: -50,
            child: Container(
              width: 200,
              height: 200,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.amber.withOpacity(0.15),
              ),
            ),
          ),

          SafeArea(
            child: Column(
              children: [
                // Close button
                Align(
                  alignment: Alignment.topRight,
                  child: IconButton(
                    icon: const Icon(Icons.close, color: Colors.white70),
                    onPressed: () => Navigator.of(context).pop(false),
                  ),
                ),

                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Column(
                      children: [
                        const SizedBox(height: 8),

                        // Crown / icon
                        Container(
                          width: 90,
                          height: 90,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const LinearGradient(
                              colors: [Color(0xFFFFD700), Color(0xFFFFA500)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.amber.withOpacity(0.4),
                                blurRadius: 20,
                                spreadRadius: 4,
                              ),
                            ],
                          ),
                          child: const Icon(Icons.workspace_premium_rounded, size: 50, color: Colors.white),
                        ),

                        const SizedBox(height: 20),
                        Text(
                          'AgriGrow Premium',
                          style: GoogleFonts.outfit(
                            fontSize: 32,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Scan tanaman tak terbatas,\ndeteksi penyakit lebih cepat & akurat.',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.inter(
                            fontSize: 16,
                            color: Colors.white70,
                            height: 1.5,
                          ),
                        ),

                        const SizedBox(height: 32),

                        // Feature list
                        _buildFeatureRow(Icons.all_inclusive, 'Scan tanaman tak terbatas'),
                        _buildFeatureRow(Icons.check_circle_outline, 'Bebas kelola tanaman'),
                        _buildFeatureRow(Icons.smart_toy_rounded, 'Analisis AI terdepan'),
                        _buildFeatureRow(Icons.medication_rounded, 'Rekomendasi obat lengkap'),
                        _buildFeatureRow(Icons.support_agent_rounded, 'Prioritas dukungan pengguna'),

                        const SizedBox(height: 32),

                        ..._plans.asMap().entries.map(
                          (e) => _buildFallbackCard(e.key, e.value),
                        ),

                        const SizedBox(height: 24),
                        _buildDokuButton(),
                        if (_pendingDokuOrderId != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Pembayaran DOKU aktif. Kembali ke aplikasi dan tunggu verifikasi otomatis.',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.inter(fontSize: 12, color: Colors.white70),
                          ),
                        ],
                        if (_isCheckingPayment) ...[
                          const SizedBox(height: 8),
                          const CircularProgressIndicator(color: Colors.white),
                        ],

                        const SizedBox(height: 16),
                        Text(
                          'Batalkan kapan saja. Langganan diproses oleh DOKU.\nDengan berlangganan, Anda menyetujui Syarat & Ketentuan kami.',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.inter(fontSize: 11, color: Colors.white38),
                        ),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeatureRow(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.amber.withOpacity(0.2),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: Colors.amber, size: 18),
          ),
          const SizedBox(width: 14),
          Text(text, style: GoogleFonts.inter(color: Colors.white, fontSize: 15)),
        ],
      ),
    );
  }


  Widget _buildFallbackCard(int index, Map<String, dynamic> plan) {
    final isSelected = _selectedIndex == index;

    return GestureDetector(
      onTap: () => setState(() => _selectedIndex = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: isSelected ? Colors.amber.withOpacity(0.15) : Colors.white.withOpacity(0.08),
          border: Border.all(
            color: isSelected ? Colors.amber : Colors.white.withOpacity(0.2),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Radio<int>(
              value: index,
              groupValue: _selectedIndex,
              activeColor: Colors.amber,
              onChanged: (v) => setState(() => _selectedIndex = v!),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        plan['title'],
                        style: GoogleFonts.outfit(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      if (plan['badge'] != null) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.amber,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(plan['badge'], style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.black)),
                        ),
                      ],
                    ],
                  ),
                  Text(plan['subtitle'], style: GoogleFonts.inter(fontSize: 12, color: Colors.white54)),
                ],
              ),
            ),
            RichText(
              text: TextSpan(
                children: [
                  TextSpan(
                    text: plan['price'],
                    style: GoogleFonts.outfit(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: isSelected ? Colors.amber : Colors.white,
                    ),
                  ),
                  TextSpan(
                    text: '\n${plan['period']}',
                    style: GoogleFonts.inter(fontSize: 11, color: Colors.white38),
                  ),
                ],
              ),
              textAlign: TextAlign.right,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDokuButton() {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton(
        onPressed: _isPurchasing ? null : _purchaseWithDoku,
        style: OutlinedButton.styleFrom(
          side: BorderSide(color: Colors.amber.shade700, width: 1.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          padding: const EdgeInsets.symmetric(vertical: 18),
          foregroundColor: Colors.amber,
        ),
        child: Text(
          _isPurchasing ? 'Membuka DOKU...' : 'Bayar dengan DOKU',
          style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}
