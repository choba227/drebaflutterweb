import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../../../core/services/admin_access_service.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/admin_csv_export.dart';

/// Console admin légère : signalements en attente + exports CSV.
class AdminDashboardPage extends StatefulWidget {
  const AdminDashboardPage({super.key});

  @override
  State<AdminDashboardPage> createState() => _AdminDashboardPageState();
}

class _AdminDashboardPageState extends State<AdminDashboardPage> {
  final _firestore = FirestoreService();
  bool _loadingAccess = true;
  bool _isAdmin = false;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _checkAccess();
  }

  Future<void> _checkAccess() async {
    final ok = await AdminAccessService.currentUserIsAdmin();
    if (!mounted) return;
    setState(() {
      _isAdmin = ok;
      _loadingAccess = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loadingAccess) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (!_isAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('Administration')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Accès réservé aux opérateurs Dréba.',
              style: GoogleFonts.poppins(fontSize: 16),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text('Admin', style: GoogleFonts.poppins(fontWeight: FontWeight.w700)),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => context.pop(),
          ),
          bottom: TabBar(
            labelStyle: GoogleFonts.poppins(fontWeight: FontWeight.w600, fontSize: 13),
            tabs: const [
              Tab(text: 'Signalements'),
              Tab(text: 'Objets perdus'),
              Tab(text: 'Exports'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildReportsTab(),
            _buildLostItemsTab(),
            _buildExportsTab(),
          ],
        ),
      ),
    );
  }

  Widget _buildReportsTab() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('driverReports')
          .where('status', isEqualTo: 'new')
          .orderBy('createdAt', descending: true)
          .limit(50)
          .snapshots(),
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs = snap.data!.docs;
        if (docs.isEmpty) {
          return Center(
            child: Text(
              'Aucun signalement en attente',
              style: GoogleFonts.poppins(color: AppTheme.grey600),
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: docs.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, i) {
            final data = docs[i].data() as Map<String, dynamic>;
            final created = (data['createdAt'] as Timestamp?)?.toDate();
            return Card(
              child: ListTile(
                title: Text(
                  data['reason']?.toString() ?? 'Signalement',
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  'Course ${data['bookingId'] ?? '—'}\n'
                  'Chauffeur ${data['driverId'] ?? '—'}\n'
                  '${created != null ? DateFormat('dd/MM/yyyy HH:mm').format(created) : ''}',
                  style: GoogleFonts.poppins(fontSize: 12),
                ),
                isThreeLine: true,
                trailing: IconButton(
                  icon: Icon(Icons.check_circle_outline,
                      color: AppTheme.primaryGreen),
                  onPressed: () => _resolveReport(docs[i].reference),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildLostItemsTab() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('lostItems')
          .where('status', isEqualTo: 'open')
          .orderBy('createdAt', descending: true)
          .limit(50)
          .snapshots(),
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs = snap.data!.docs;
        if (docs.isEmpty) {
          return Center(
            child: Text(
              'Aucun objet perdu en attente',
              style: GoogleFonts.poppins(color: AppTheme.grey600),
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: docs.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, i) {
            final data = docs[i].data() as Map<String, dynamic>;
            return Card(
              child: ListTile(
                title: Text(
                  data['itemDescription']?.toString() ?? 'Objet perdu',
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  'Course ${data['bookingId'] ?? '—'}',
                  style: GoogleFonts.poppins(fontSize: 12),
                ),
                trailing: IconButton(
                  icon: Icon(Icons.check, color: AppTheme.primaryGreen),
                  onPressed: () => docs[i].reference.update({
                    'status': 'resolved',
                    'resolvedAt': FieldValue.serverTimestamp(),
                  }),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildExportsTab() {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Exports comptabilité',
            style: GoogleFonts.poppins(
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 16),
          _exportButton(
            'Exporter les réservations',
            Icons.receipt_long,
            _exportBookings,
          ),
          const SizedBox(height: 10),
          _exportButton(
            'Exporter les chauffeurs',
            Icons.local_taxi,
            _exportDrivers,
          ),
          const SizedBox(height: 10),
          _exportButton(
            'Exporter les clients',
            Icons.people,
            _exportClients,
          ),
        ],
      ),
    );
  }

  Widget _exportButton(String label, IconData icon, VoidCallback onTap) {
    return FilledButton.icon(
      onPressed: _exporting ? null : onTap,
      icon: Icon(icon),
      label: Text(label, style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
      style: FilledButton.styleFrom(
        backgroundColor: AppTheme.primaryOrange,
        padding: const EdgeInsets.symmetric(vertical: 14),
      ),
    );
  }

  Future<void> _resolveReport(DocumentReference ref) async {
    await ref.update({
      'status': 'reviewed',
      'reviewedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> _exportBookings() async {
    setState(() => _exporting = true);
    try {
      final list = await _firestore.watchAllBookings().first;
      await AdminCsvExport.exportBookings(list);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _exportDrivers() async {
    setState(() => _exporting = true);
    try {
      final list = await _firestore.watchAllDrivers().first;
      await AdminCsvExport.exportDrivers(list);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _exportClients() async {
    setState(() => _exporting = true);
    try {
      final list = await _firestore.watchAllClients().first;
      await AdminCsvExport.exportClients(list);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }
}
