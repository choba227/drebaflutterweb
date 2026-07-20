import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:share_plus/share_plus.dart';

import '../../../../core/models/client_model.dart';
import '../../../../core/services/deep_link_service.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/app_navigation_helper.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/utils/responsive_helper.dart';

/// Page Parrainage : afficher le code du client, saisir un code parrain, stats.
class ClientReferralPage extends StatefulWidget {
  const ClientReferralPage({super.key});

  @override
  State<ClientReferralPage> createState() => _ClientReferralPageState();
}

class _ClientReferralPageState extends State<ClientReferralPage> {
  final _firestore = FirestoreService();
  final _codeController = TextEditingController();

  String? _clientId;
  String? _referralCode;
  Client? _client;
  bool _loadingCode = true;
  bool _loadingClient = true;
  bool _submittingCode = false;
  String? _codeError;
  Map<String, dynamic>? _referralConfig;
  bool _loadingConfig = true;

  @override
  void initState() {
    super.initState();
    _loadSessionAndData();
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _loadSessionAndData() async {
    final phone = await SessionService.getClientPhoneE164();
    if (phone == null) {
      if (mounted) AppNavigationHelper.openClientLogin(context);
      return;
    }
    final phone8 = phone.replaceAll('+227', '').replaceAll(RegExp(r'\D'), '');
    final explicitId = await SessionService.getClientId();
    final cid = explicitId ?? (phone8.length >= 8 ? phone8 : null);
    if (cid == null || !mounted) return;

    setState(() {
      _clientId = cid;
      _loadingCode = true;
      _loadingClient = true;
    });

    try {
      final code = await _firestore.getOrCreateClientReferralCode(cid);
      final client = await _firestore.getClient(cid);
      final config = await _firestore.getReferralConfig();
      if (!mounted) return;
      setState(() {
        _referralCode = code;
        _client = client;
        _referralConfig = config;
        _loadingCode = false;
        _loadingClient = false;
        _loadingConfig = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _loadingCode = false;
          _loadingClient = false;
          _loadingConfig = false;
        });
      }
    }
  }

  Future<void> _copyCode() async {
    if (_referralCode == null || _referralCode!.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: _referralCode!));
    HapticFeedbackHelper.light();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Code copié dans le presse-papiers'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _shareCode() async {
    if (_referralCode == null || _referralCode!.isEmpty) return;
    final webLink = DeepLinkService.getReferralWebLink(_referralCode!);
    final deepLink = DeepLinkService.getReferralDeepLink(_referralCode!);
    await Share.share(
      'Rejoins Taxi Dreba avec mon code parrain ${_referralCode!} '
      'et gagne des crédits sur ta première course !\n$webLink\n$deepLink',
    );
    HapticFeedbackHelper.light();
  }

  static const int _maxReferralCodeLength = 20;

  Future<void> _validateReferralCode() async {
    final code = _codeController.text.trim();
    if (code.isEmpty) {
      setState(() => _codeError = 'Saisissez un code.');
      return;
    }
    if (code.length > _maxReferralCodeLength) {
      setState(() => _codeError = 'Code trop long.');
      return;
    }
    if (_clientId == null) return;
    if (_client?.referredByClientId != null) {
      setState(() => _codeError = 'Un parrain est déjà associé à votre compte.');
      return;
    }

    setState(() {
      _codeError = null;
      _submittingCode = true;
    });

    try {
      await _firestore.applyReferralCodeForClient(
        clientId: _clientId!,
        code: code,
      );
      if (!mounted) return;
      _codeController.clear();
      await _loadSessionAndData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Code parrainage accepté. Faites une course pour activer les bonus.'),
          backgroundColor: AppTheme.primaryGreen,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final message = _userFacingReferralError(e);
      setState(() {
        _codeError = message;
        _submittingCode = false;
      });
    }
  }

  /// Message d'erreur utilisateur sans exposer de détail technique.
  String _userFacingReferralError(Object e) {
    final s = e is Exception ? e.toString().replaceFirst('Exception: ', '') : '';
    if (s.contains('Code de parrainage vide') ||
        s.contains('Code parrainage invalide') ||
        s.contains('Format du code invalide') ||
        s.contains('Code de parrainage trop long')) return 'Code invalide.';
    if (s.contains('parrain est déjà associé')) return 'Un parrain est déjà associé à votre compte.';
    if (s.contains('parrainer vous')) return 'Vous ne pouvez pas vous parrainer vous‑même.';
    if (s.contains('désactivé')) return 'Le programme de parrainage est momentanément désactivé.';
    if (s.contains('limite') && s.contains('attente')) return 'Ce parrain a atteint la limite de parrainages en attente.';
    if (s.contains('Client introuvable') || s.contains('Identifiant client')) return 'Compte introuvable. Réessayez plus tard.';
    return 'Une erreur est survenue. Réessayez.';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hp = ResponsiveHelper.horizontalPadding(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Parrainage',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(hp),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Parrainez des amis et gagnez des crédits sur votre portefeuille quand ils réalisent leur première course.',
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (!_loadingConfig && _referralConfig != null) ...[
                const SizedBox(height: 12),
                _buildConfigBanner(theme, isDark),
              ],
              SizedBox(height: ResponsiveHelper.sectionSpacing(context)),

              // Mon code
              _sectionTitle(theme, 'Mon code de parrainage'),
              const SizedBox(height: 8),
              if (_loadingCode)
                const Center(child: Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator(strokeWidth: 2),
                ))
              else
                Material(
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  elevation: 1,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      children: [
                        Expanded(
                          child: SelectableText(
                            _referralCode ?? '—',
                            style: GoogleFonts.poppins(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 2,
                              color: AppTheme.primaryOrange,
                            ),
                          ),
                        ),
                        FilledButton.icon(
                          onPressed: _referralCode != null ? _copyCode : null,
                          icon: const Icon(Icons.copy, size: 20),
                          label: const Text('Copier'),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.primaryOrange,
                            foregroundColor: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton.icon(
                          onPressed: _referralCode != null ? _shareCode : null,
                          icon: const Icon(Icons.share, size: 20),
                          label: const Text('Partager'),
                        ),
                      ],
                    ),
                  ),
                ),

              SizedBox(height: ResponsiveHelper.sectionSpacing(context)),

              // J'ai un code (si pas déjà parrainé)
              if (_client != null && _client!.referredByClientId == null) ...[
                _sectionTitle(theme, 'J\'ai un code parrain'),
                const SizedBox(height: 8),
                TextField(
                  controller: _codeController,
                  decoration: InputDecoration(
                    hintText: 'Ex: DRE123456',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    errorText: _codeError,
                  ),
                  textCapitalization: TextCapitalization.characters,
                  maxLength: _maxReferralCodeLength,
                  onChanged: (_) => setState(() => _codeError = null),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _submittingCode ? null : _validateReferralCode,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.primaryGreen,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: _submittingCode
                        ? const SizedBox(
                            height: 22,
                            width: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Valider le code'),
                  ),
                ),
                SizedBox(height: ResponsiveHelper.sectionSpacing(context)),
              ] else if (_client?.referredByClientId != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Row(
                    children: [
                      Icon(Icons.check_circle, color: AppTheme.primaryGreen, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        'Vous avez déjà utilisé un code parrain.',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),

              // Stats
              _sectionTitle(theme, 'Vos parrainages'),
              const SizedBox(height: 8),
              if (_loadingClient)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              else
                Material(
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  elevation: 1,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _statRow(
                          'Parrainages en attente (1ère course)',
                          '${_client?.referralInvites ?? 0}',
                        ),
                        const SizedBox(height: 12),
                        _statRow(
                          'Personnes parrainées (1ère course faite)',
                          '${_client?.referralConversions ?? 0}',
                        ),
                        const SizedBox(height: 12),
                        _statRow(
                          'Crédits gagnés (parrainage)',
                          '${(_client?.referralRewardsTotal ?? 0).toStringAsFixed(0)} FCFA',
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildConfigBanner(ThemeData theme, bool isDark) {
    final config = _referralConfig!;
    final enabled = config['enabled'] == true;
    final parrain =
        (config['rewardParrainAmount'] as num?)?.toDouble() ?? 0.0;
    final filleul =
        (config['rewardFilleulAmount'] as num?)?.toDouble() ?? 0.0;
    final minRide = (config['minRidePrice'] as num?)?.toDouble() ?? 0.0;

    if (!enabled) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isDark ? AppTheme.darkCard : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? AppTheme.darkBorder : AppTheme.grey200,
          ),
        ),
        child: Text(
          'Le programme de parrainage est momentanément indisponible.',
          style: GoogleFonts.poppins(
            fontSize: 13,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppTheme.darkBorder : AppTheme.grey200,
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                  color: AppTheme.primaryBlack,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.card_giftcard_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Bonus actuels',
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Parrain : ${parrain.toStringAsFixed(0)} FCFA · Filleul : ${filleul.toStringAsFixed(0)} FCFA'
                      '${minRide > 0 ? ' · Course min. ${minRide.toStringAsFixed(0)} FCFA' : ''}',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        height: 1.35,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_referralCode != null) ...[
            const SizedBox(height: 12),
            SizedBox(
              height: 40,
              child: ElevatedButton(
                onPressed: _shareCode,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryBlack,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
                child: Text(
                  'Partager mon code',
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _sectionTitle(ThemeData theme, String title) {
    return Text(
      title,
      style: GoogleFonts.poppins(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: theme.colorScheme.onSurface,
      ),
    );
  }

  Widget _statRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: GoogleFonts.poppins(
            fontSize: 14,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        Text(
          value,
          style: GoogleFonts.poppins(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppTheme.primaryOrange,
          ),
        ),
      ],
    );
  }
}
