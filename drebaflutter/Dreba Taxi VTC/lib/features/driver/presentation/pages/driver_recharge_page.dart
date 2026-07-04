import 'package:crypto/crypto.dart';
import 'package:cross_file/cross_file.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/services/wallet_service.dart';
import '../../../../core/services/recharge_service.dart';
import '../../../../core/services/recharge_ocr_service.dart';
import '../../../../core/services/sound_service.dart';
import '../../../../core/services/app_analytics_service.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/app_navigation_helper.dart';
import '../../../../core/utils/responsive_helper.dart';
import '../../../../core/widgets/recharge_receipt_widget.dart';
import '../../../../core/widgets/skeleton_loading.dart';

const String _kDrebaWhatsAppNumber = '+22787776776';

class DriverRechargePage extends StatefulWidget {
  const DriverRechargePage({
    super.key,
    this.bannerReason,
    this.shortfallAmount,
    this.requiredCommission,
  });

  /// ex. `commission` — affiche une bannière contextuelle.
  final String? bannerReason;
  final double? shortfallAmount;
  final double? requiredCommission;

  @override
  State<DriverRechargePage> createState() => _DriverRechargePageState();
}

class _DriverRechargePageState extends State<DriverRechargePage> {
  final _codeController = TextEditingController();
  final _storageService = StorageService();
  final _firestore = FirestoreService();

  String? _driverId;
  String? _driverName;
  String? _driverPhone;
  String? _driverPhoneE164;
  double? _selectedAmount;
  bool _isProcessing = false;
  bool _isUploadingReceipt = false;

  XFile? _receiptFile;
  String? _receiptFileName;
  String _receiptType = 'image';
  String _receiptMethod = 'nita';

  final List<double> _rechargeAmounts = [1000, 2000, 3000, 5000, 10000, 20000];
  final _customAmountController = TextEditingController();
  bool _useCustomAmount = false;

  @override
  void initState() {
    super.initState();
    _loadSession();
  }

  @override
  void dispose() {
    _codeController.dispose();
    _customAmountController.dispose();
    super.dispose();
  }

  double? get _effectiveSelectedAmount {
    if (_useCustomAmount) {
      final v = double.tryParse(
          _customAmountController.text.replaceAll(RegExp(r'[^\d.]'), ''));
      if (v != null && v >= 500 && v <= 500000) return v;
      return null;
    }
    return _selectedAmount;
  }

  Future<void> _loadSession() async {
    final driverId = await SessionService.getDriverId();
    if (driverId == null) {
      if (mounted) AppNavigationHelper.openDriverLogin(context);
      return;
    }
    final name = await SessionService.getDriverName();
    final phoneE164 = await SessionService.getDriverPhoneE164();
    final phone8 = phoneE164 == null
        ? null
        : phoneE164.replaceAll('+227', '').replaceAll(RegExp(r'\D'), '');
    if (!mounted) return;
    setState(() {
      _driverId = driverId;
      _driverName = name ?? 'Chauffeur';
      _driverPhone = phone8 ?? '';
      _driverPhoneE164 = phoneE164;
    });
    await WalletService.ensureDriverWallet(driverId);
  }

  Future<void> _openWhatsAppRechargeRequest() async {
    final amount = _effectiveSelectedAmount;
    if (amount == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Veuillez sélectionner un montant')),
      );
      return;
    }
    final amountInt = amount.toInt();
    final name = _driverName ?? 'Chauffeur';
    final phone = _driverPhone ?? '';
    final driverId = _driverId ?? '';
    final message = 'Bonjour, je suis *$name*, chauffeur Taxi DREBA. '
        'Je souhaite recharger mon compte de *${amountInt.toString()} FCFA*. '
        'Mon numéro: $phone. ID: $driverId';
    final uri = Uri.parse(
      'https://wa.me/$_kDrebaWhatsAppNumber?text=${Uri.encodeComponent(message)}',
    );
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        await launchUrl(uri, mode: LaunchMode.platformDefault);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                'Impossible d\'ouvrir WhatsApp. Essayez: wa.me/$_kDrebaWhatsAppNumber'),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
    }
  }

  Future<void> _processRechargeByCode() async {
    if (_driverId == null) return;
    final amount = _effectiveSelectedAmount;
    if (amount == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Veuillez sélectionner un montant')),
      );
      return;
    }
    final rawInput = _codeController.text.trim();
    if (rawInput.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Veuillez entrer le code de recharge')),
      );
      return;
    }
    if (!mounted) return;
    setState(() => _isProcessing = true);
    try {
      final result = await RechargeService.processRechargeForDriver(
        driverId: _driverId!,
        rawInput: rawInput,
        expectedAmount: amount,
      );

      if (mounted) {
        if (result.success) {
          SoundService().playRechargeSuccess();
          AppAnalyticsService.logPaymentCompleted(
            role: 'driver',
            method: 'wallet',
            value: result.amount,
          );
          final amount = result.amount ?? 0;
          final balanceAfter = result.newBalance ?? 0;
          final balanceBefore = balanceAfter - amount;
          setState(() {
            _codeController.clear();
            _selectedAmount = null;
            _useCustomAmount = false;
            _customAmountController.clear();
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '✅ Recharge réussie ! Montant: ${amount.toStringAsFixed(0)} FCFA',
              ),
              backgroundColor: AppTheme.accentGold,
              duration: const Duration(seconds: 2),
            ),
          );
          if (context.mounted) {
            await RechargeReceiptWidget.showReceiptDialog(
              context,
              data: RechargeReceiptData(
                userName: _driverName ?? 'Chauffeur',
                amount: amount,
                balanceBefore: balanceBefore,
                balanceAfter: balanceAfter,
                paymentMethod: 'Code de transaction',
                dateTime: DateTime.now(),
                deductions: [],
                isDriver: true,
              ),
            );
          }
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(result.error ?? 'Erreur lors de la recharge'),
              backgroundColor: AppTheme.errorRed,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur: $e'),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  String _sanitizeFileName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'recu';
    return trimmed.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  }

  Future<void> _pickReceiptImage(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final image = await picker.pickImage(
        source: source,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );
      if (image == null) return;
      final name = image.name.isNotEmpty
          ? image.name
          : image.path.split('/').last;
      if (!mounted) return;
      setState(() {
        _receiptFile = image;
        _receiptFileName = name;
        _receiptType = 'image';
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur sélection image: $e'),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
    }
  }

  Future<void> _pickReceiptPdf() async {
    if (kIsWeb) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Sur le web, utilisez une photo du reçu (PDF non supporté).',
            ),
            backgroundColor: AppTheme.primaryOrange,
          ),
        );
      }
      return;
    }
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.single;
      final path = file.path;
      if (path == null || path.isEmpty) {
        throw Exception('Fichier PDF introuvable');
      }
      if (!mounted) return;
      setState(() {
        _receiptFile = XFile(path, name: file.name);
        _receiptFileName = file.name;
        _receiptType = 'pdf';
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur sélection PDF: $e'),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
    }
  }

  Future<void> _submitReceiptRecharge() async {
    if (_driverId == null || _driverId!.isEmpty) return;
    if (_receiptFile == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ajoutez un reçu (photo ou PDF).')),
      );
      return;
    }

    setState(() => _isUploadingReceipt = true);
    try {
      OcrReceiptResult ocrResult;
      if (kIsWeb) {
        final manualAmount = _effectiveSelectedAmount;
        if (manualAmount == null || manualAmount < 500) {
          throw Exception(
            'Sélectionnez un montant (≥ 500 F) avant d\'envoyer le reçu sur le web.',
          );
        }
        ocrResult = OcrReceiptResult(
          amount: manualAmount,
          drebaValid: true,
        );
      } else {
        ocrResult = await RechargeOcrService.extractAmountAndValidateFromXFile(
          _receiptFile!,
        );
      }
      if (!ocrResult.drebaValid || ocrResult.errorMessage != null) {
        if (mounted) {
          setState(() => _isUploadingReceipt = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(ocrResult.errorMessage ?? 'Reçu incorrect ou illisible.'),
              backgroundColor: AppTheme.errorRed,
            ),
          );
        }
        return;
      }
      final amountFromOcr = ocrResult.amount;
      final amount = amountFromOcr ?? _effectiveSelectedAmount;
      if (amount == null || amount < 500) {
        if (mounted) {
          setState(() => _isUploadingReceipt = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(ocrResult.errorMessage ?? 'Montant non détecté. Sélectionnez un montant ou prenez une photo plus lisible.'),
              backgroundColor: AppTheme.errorRed,
            ),
          );
        }
        return;
      }

      final receiptHash = await _computeReceiptHash();
      if (receiptHash != null) {
        final alreadyUsed = await _firestore.isReceiptHashUsed(receiptHash);
        if (alreadyUsed && mounted) {
          setState(() => _isUploadingReceipt = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Ce reçu a déjà été utilisé. Utilisez un autre justificatif.',
              ),
              backgroundColor: AppTheme.errorRed,
            ),
          );
          return;
        }
      }

      final driverPhoneE164 = _driverPhoneE164;
      if (driverPhoneE164 == null || driverPhoneE164.isEmpty) {
        throw Exception('Numéro chauffeur introuvable');
      }
      final fileName = _sanitizeFileName(_receiptFileName ?? 'recu');
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final ext = _receiptType == 'pdf' && !fileName.toLowerCase().endsWith('.pdf')
          ? '.pdf'
          : '';
      final path = 'driverRechargeReceipts/${_driverId!}/${timestamp}_$fileName$ext';
      final receiptUrl = await _storageService.uploadXFile(
        _receiptFile!,
        path.endsWith('.jpg') || path.endsWith('.jpeg') || path.endsWith('.png')
            ? path
            : '${path.split('.').first}.jpg',
      );

      final driverName = _driverName ?? 'Chauffeur';
      final driverPhone = _driverPhone ?? '';
      final requestId = await _firestore.createDriverRechargeReceiptRequest(
        driverId: _driverId!,
        driverName: driverName,
        driverPhone: driverPhone,
        driverPhoneE164: driverPhoneE164,
        amount: amount,
        method: _receiptMethod,
        receiptUrl: receiptUrl,
        receiptFileName: fileName,
        receiptType: _receiptType,
        receiptHash: receiptHash,
      );

      final shouldAutoApprove = await _shouldAutoApproveReceipt(amount);
      if (shouldAutoApprove) {
        final approved = await _firestore.autoApproveDriverRechargeReceipt(
          requestId: requestId,
          driverId: _driverId!,
          amount: amount,
          method: _receiptMethod,
          receiptHash: receiptHash,
        );
        if (mounted && approved) {
          SoundService().playRechargeSuccess();
          AppAnalyticsService.logPaymentCompleted(
            role: 'driver',
            method: _receiptMethod,
            value: amount,
          );
          final balanceAfter = await WalletService.getDriverBalance(_driverId!);
          final balanceBefore = balanceAfter - amount;
          if (mounted) {
            await RechargeReceiptWidget.showReceiptDialog(
              context,
              data: RechargeReceiptData(
                userName: _driverName ?? 'Chauffeur',
                amount: amount,
                balanceBefore: balanceBefore,
                balanceAfter: balanceAfter,
                paymentMethod: 'Reçu ${_receiptMethod.toUpperCase()}',
                dateTime: DateTime.now(),
                deductions: [],
                isDriver: true,
              ),
            );
          }
        }
        if (mounted && !approved) {
          setState(() => _isUploadingReceipt = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Ce reçu a déjà été utilisé par une autre demande.',
              ),
              backgroundColor: AppTheme.errorRed,
            ),
          );
          return;
        }
      }

      if (mounted) {
        setState(() {
          _receiptFile = null;
          _receiptFileName = null;
          _receiptType = 'image';
          _receiptMethod = 'nita';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(shouldAutoApprove
                ? 'Recharge validée automatiquement. Réf: $requestId.'
                : 'Reçu envoyé. Référence: $requestId. Validation en cours.'),
            backgroundColor:
                shouldAutoApprove ? AppTheme.successGreen : AppTheme.accentGold,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur envoi reçu: $e'),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploadingReceipt = false);
    }
  }

  /// Calcule le hash du reçu pour éviter la réutilisation (même logique que client).
  Future<String?> _computeReceiptHash() async {
    if (_receiptFile == null) return null;
    try {
      final bytes = await _receiptFile!.readAsBytes();
      final digest = sha256.convert(bytes);
      return digest.toString();
    } catch (_) {
      return null;
    }
  }

  Future<bool> _shouldAutoApproveReceipt(double amount) async {
    if (_receiptFile == null) return false;
    final size = await _receiptFile!.length();
    if (size < 5 * 1024) return false;
    if (!['nita', 'amana'].contains(_receiptMethod)) return false;
    if (amount < 500 || amount > 500000) return false;
    return true;
  }

  String _rechargeStatusLabel(String status) {
    switch (status.toLowerCase()) {
      case 'approved':
        return 'Approuvée';
      case 'rejected':
        return 'Rejetée';
      case 'revoked':
        return 'Révoquée';
      case 'pending':
      default:
        return 'En attente';
    }
  }

  Color _rechargeStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'approved':
        return AppTheme.successGreen;
      case 'rejected':
        return AppTheme.errorRed;
      case 'revoked':
        return AppTheme.primaryBlack;
      case 'pending':
      default:
        return AppTheme.accentGold;
    }
  }

  String _formatDateTime(DateTime? dt) {
    if (dt == null) return '—';
    try {
      return DateFormat('dd/MM/yyyy HH:mm', 'fr').format(dt);
    } catch (_) {
      return DateFormat('dd/MM/yyyy HH:mm').format(dt);
    }
  }

  Widget _buildCommissionRechargeBanner() {
    final shortfall = widget.shortfallAmount?.round() ?? 0;
    final required = widget.requiredCommission?.round();
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.primaryOrange.withOpacity(0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.primaryOrange.withOpacity(0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, color: AppTheme.primaryOrange, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              required != null && required > 0
                  ? 'Commission requise pour accepter la course : $required FCFA. '
                      'Rechargez au moins $shortfall FCFA pour compléter vos fonds opérationnels.'
                  : 'Rechargez votre compte pour payer la commission à l\'acceptation d\'une course.',
              style: GoogleFonts.poppins(
                fontSize: 13,
                color: AppTheme.grey800,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final surfaceColor = isDark ? AppTheme.darkScaffold : Colors.white;
    final onSurface = theme.colorScheme.onSurface;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: surfaceColor,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            if (widget.bannerReason == 'commission')
              _buildCommissionRechargeBanner(),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(
                    ResponsiveHelper.horizontalPadding(context)),
                child: RepaintBoundary(
                  child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 20),
                    _buildBalanceCard(),
                    const SizedBox(height: 28),
                    Text(
                      'Moyens de recharge',
                      style: GoogleFonts.poppins(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: onSurface,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildInstructions(),
                    const SizedBox(height: 24),
                    _buildOption3Receipt(),
                    const SizedBox(height: 28),
                    Text(
                      'Montant de recharge',
                      style: GoogleFonts.poppins(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: onSurface,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildAmountSelector(),
                    const SizedBox(height: 28),
                    _buildOption1WhatsApp(),
                    const SizedBox(height: 24),
                    _buildOption2Code(),
                    const SizedBox(height: 28),
                    Text(
                      'Statut des recharges par reçu',
                      style: GoogleFonts.poppins(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: onSurface,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildReceiptStatusList(),
                    const SizedBox(height: 32),
                  ],
                ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final surfaceColor = isDark ? AppTheme.darkSurfaceContainer : Colors.white;
    final onSurface = theme.colorScheme.onSurface;
    final horizontalPadding = ResponsiveHelper.horizontalPadding(context);
    final iconSize = ResponsiveHelper.iconSize(context);
    final titleSize = ResponsiveHelper.titleFontSize(context);

    return Container(
      padding: EdgeInsets.fromLTRB(horizontalPadding, 16, horizontalPadding, 12),
      decoration: BoxDecoration(
        color: surfaceColor,
        boxShadow: ResponsiveHelper.cardShadows(context),
      ),
      child: Row(
        children: [
          IconButton(
            icon: Icon(Icons.arrow_back,
                color: onSurface, size: iconSize),
            onPressed: () => context.pop(),
          ),
          Expanded(
            child: Text(
              'Recharger mon compte',
              style: GoogleFonts.poppins(
                fontSize: titleSize * 1.1,
                fontWeight: FontWeight.w700,
                color: onSurface,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBalanceCard() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final secondaryColor = isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final driverId = _driverId;
    if (driverId == null) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              AppTheme.accentGold.withOpacity(0.15),
              AppTheme.accentGold.withOpacity(0.05),
            ],
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.accentGold.withOpacity(0.3)),
        ),
        child: Row(
          children: [
            Text(
              'Solde actuel',
              style: GoogleFonts.poppins(fontSize: 14, color: secondaryColor),
            ),
            const SizedBox(width: 16),
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppTheme.accentGold,
              ),
            ),
          ],
        ),
      );
    }
    return StreamBuilder<double>(
      stream: WalletService.watchDriverBalance(driverId),
      builder: (context, snapshot) {
        final balance = snapshot.data ?? 0.0;
        final isLoading = snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData;
        return Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                AppTheme.accentGold.withOpacity(0.15),
                AppTheme.accentGold.withOpacity(0.05),
              ],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.accentGold.withOpacity(0.3)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Solde actuel',
                    style: GoogleFonts.poppins(
                        fontSize: 14, color: secondaryColor),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    isLoading
                        ? 'Chargement...'
                        : '${balance.toStringAsFixed(0)} FCFA',
                    style: GoogleFonts.poppins(
                      fontSize: 32,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.accentGold,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildInstructions() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppTheme.darkCard : AppTheme.grey50;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildInstructionStep(
              '1',
              'Envoyez votre reçu (photo ou PDF) NITA/AMANA pour validation.'),
          const SizedBox(height: 12),
          _buildInstructionStep(
              '2',
              'Demande par WhatsApp : envoyez un message avec le montant, votre nom et numéro.'),
          const SizedBox(height: 12),
          _buildInstructionStep(
              '3',
              'Saisie du code de recharge (NITA, AMANA ou code DRB).'),
        ],
      ),
    );
  }

  Widget _buildInstructionStep(String number, String text) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: const BoxDecoration(
            color: AppTheme.accentGold,
            shape: BoxShape.circle,
          ),
          child: Center(
            child: Text(
              number,
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: GoogleFonts.poppins(
                fontSize: 14, color: onSurface),
          ),
        ),
      ],
    );
  }

  Widget _buildAmountSelector() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppTheme.darkCard : Colors.white;
    final onSurface = theme.colorScheme.onSurface;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey300;
    final secondaryColor = isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final hintColor = isDark ? AppTheme.darkTextTertiary : AppTheme.grey500;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: _rechargeAmounts.map((amount) {
            final isSelected = !_useCustomAmount && _selectedAmount == amount;
            return GestureDetector(
              onTap: () => setState(() {
                _useCustomAmount = false;
                _customAmountController.clear();
                _selectedAmount = isSelected ? null : amount;
              }),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                decoration: BoxDecoration(
                  color: isSelected ? AppTheme.accentGold : cardBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isSelected ? AppTheme.accentGold : borderColor,
                    width: isSelected ? 2 : 1,
                  ),
                ),
                child: Text(
                  '${amount.toStringAsFixed(0)} FCFA',
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: isSelected ? theme.colorScheme.onPrimary : onSurface,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _customAmountController,
                keyboardType: TextInputType.number,
                style: GoogleFonts.poppins(color: onSurface),
                decoration: InputDecoration(
                  hintText: 'Montant personnalisé (500 - 500 000 FCFA)',
                  hintStyle: GoogleFonts.poppins(
                    fontSize: 14,
                    color: hintColor,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: _useCustomAmount
                          ? AppTheme.accentGold
                          : borderColor,
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: borderColor),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                      color: AppTheme.accentGold,
                      width: 2,
                    ),
                  ),
                  suffixText: 'FCFA',
                  suffixStyle: GoogleFonts.poppins(
                    fontSize: 14,
                    color: secondaryColor,
                  ),
                  fillColor: isDark ? AppTheme.darkCard : null,
                  filled: isDark,
                ),
                onTap: () => setState(() {
                  _useCustomAmount = true;
                  _selectedAmount = null;
                }),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildOption1WhatsApp() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppTheme.darkCard : Colors.white;
    final onSurface = theme.colorScheme.onSurface;
    final secondaryColor = isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey300;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.accentGold.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(Icons.chat_rounded,
                    color: AppTheme.accentGold, size: 24),
              ),
              const SizedBox(width: 12),
              Text(
                '2. Demande par WhatsApp',
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Envoyez un message WhatsApp à Dréba avec le montant choisi. L\'équipe vous enverra un code de recharge.',
            style: GoogleFonts.poppins(fontSize: 14, color: secondaryColor),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _openWhatsAppRechargeRequest,
              icon: const Icon(Icons.chat, size: 20),
              label: const Text('Ouvrir WhatsApp'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.accentGold,
                foregroundColor: theme.colorScheme.onPrimary,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOption2Code() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppTheme.darkCard : Colors.white;
    final onSurface = theme.colorScheme.onSurface;
    final secondaryColor = isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey300;
    final fillColor = isDark ? AppTheme.darkSurfaceContainer : AppTheme.grey50;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: onSurface.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(Icons.pin_rounded,
                    color: onSurface, size: 24),
              ),
              const SizedBox(width: 12),
              Text(
                '3. Saisie du code de recharge',
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Entrez le code reçu (NITA, AMANA ou DRB).',
            style: GoogleFonts.poppins(fontSize: 14, color: secondaryColor),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _codeController,
            decoration: InputDecoration(
              hintText: 'Ex: MYNITA... ou DRB...',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: borderColor),
              ),
              filled: true,
              fillColor: fillColor,
            ),
            style: GoogleFonts.poppins(color: onSurface),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _isProcessing ? null : _processRechargeByCode,
              style: ElevatedButton.styleFrom(
                backgroundColor: theme.colorScheme.primary,
                foregroundColor: theme.colorScheme.onPrimary,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              child: _isProcessing
                  ? SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor:
                            AlwaysStoppedAnimation<Color>(theme.colorScheme.onPrimary),
                      ),
                    )
                  : Text(
                      'Recharger avec le code',
                      style: GoogleFonts.poppins(
                          fontSize: 16, fontWeight: FontWeight.w600),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOption3Receipt() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppTheme.darkCard : Colors.white;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey300;

    final hasFile = _receiptFile != null;
    final fileLabel = _receiptFileName ?? 'Aucun reçu sélectionné';
    final fileTypeLabel = _receiptType == 'pdf' ? 'PDF' : 'Photo';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.accentGold.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(Icons.upload_file,
                    color: AppTheme.accentGold, size: 24),
              ),
              const SizedBox(width: 12),
              Text(
                '1. Envoyer un reçu',
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Ajoutez votre reçu NITA/AMANA (photo ou PDF). Validation manuelle.',
            style: GoogleFonts.poppins(fontSize: 14, color: isDark ? AppTheme.darkTextSecondary : AppTheme.grey600),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _receiptMethod,
            decoration: InputDecoration(
              labelText: 'Méthode',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: borderColor),
              ),
              filled: true,
              fillColor: isDark ? AppTheme.darkSurfaceContainer : AppTheme.grey50,
            ),
            items: const [
              DropdownMenuItem(value: 'nita', child: Text('NITA')),
              DropdownMenuItem(value: 'amana', child: Text('AMANA')),
            ],
            onChanged: (value) {
              if (value == null) return;
              setState(() => _receiptMethod = value);
            },
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              OutlinedButton.icon(
                onPressed: _isUploadingReceipt
                    ? null
                    : () => _pickReceiptImage(ImageSource.camera),
                icon: const Icon(Icons.photo_camera_outlined, size: 18),
                label: const Text('Caméra'),
              ),
              OutlinedButton.icon(
                onPressed: _isUploadingReceipt
                    ? null
                    : () => _pickReceiptImage(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined, size: 18),
                label: const Text('Galerie'),
              ),
              OutlinedButton.icon(
                onPressed: _isUploadingReceipt ? null : _pickReceiptPdf,
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                label: const Text('PDF'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? AppTheme.darkSurfaceContainer : AppTheme.grey50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: borderColor),
            ),
            child: Row(
              children: [
                Icon(
                  _receiptType == 'pdf'
                      ? Icons.picture_as_pdf_outlined
                      : Icons.image_outlined,
                  size: 18,
                  color: isDark ? AppTheme.darkTextSecondary : AppTheme.grey600,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    hasFile ? '$fileLabel ($fileTypeLabel)' : fileLabel,
                    style: GoogleFonts.poppins(
                      fontSize: 13,
                      color: isDark ? AppTheme.darkTextSecondary : AppTheme.grey700,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (hasFile)
                  IconButton(
                    onPressed: () => setState(() {
                      _receiptFile = null;
                      _receiptFileName = null;
                      _receiptType = 'image';
                    }),
                    icon: const Icon(Icons.close, size: 18),
                    color: isDark ? AppTheme.darkTextTertiary : AppTheme.grey500,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _isUploadingReceipt ? null : _submitReceiptRecharge,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.accentGold,
                foregroundColor: theme.colorScheme.onPrimary,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              child: _isUploadingReceipt
                  ? SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor:
                            AlwaysStoppedAnimation<Color>(theme.colorScheme.onSurface),
                      ),
                    )
                  : Text(
                      'Envoyer le reçu',
                      style: GoogleFonts.poppins(
                          fontSize: 16, fontWeight: FontWeight.w600),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReceiptStatusList() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? AppTheme.darkCard : Colors.white;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey300;
    final tertiaryColor = isDark ? AppTheme.darkTextTertiary : AppTheme.grey500;
    final driverId = _driverId;
    if (driverId == null) {
      return Text(
        'Session introuvable',
        style: GoogleFonts.poppins(color: tertiaryColor),
      );
    }
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _firestore.watchDriverRechargeRequests(driverId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SkeletonListLoading(itemCount: 3);
        }
        if (snapshot.hasError) {
          return Text(
            'Erreur: ${snapshot.error}',
            style: GoogleFonts.poppins(color: AppTheme.errorRed),
          );
        }
        final items = snapshot.data ?? [];
        if (items.isEmpty) {
          return Text(
            'Aucune recharge par reçu pour le moment.',
            style: GoogleFonts.poppins(color: tertiaryColor),
          );
        }
        return Column(
          children: items.map((item) {
            final status = (item['status'] ?? 'pending').toString();
            final statusColor = _rechargeStatusColor(status);
            final method = (item['method'] ?? '').toString().toUpperCase();
            final amount = (item['amount'] as num?)?.toDouble() ?? 0.0;
            final createdAt = item['createdAt'] as DateTime?;
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderColor),
              ),
              child: Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: statusColor.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      _rechargeStatusLabel(status),
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: statusColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$method • ${amount.toStringAsFixed(0)} FCFA',
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          createdAt != null
                              ? _formatDateTime(createdAt)
                              : '—',
                          style: GoogleFonts.poppins(
                            fontSize: 11,
                            color: tertiaryColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        );
      },
    );
  }
}
