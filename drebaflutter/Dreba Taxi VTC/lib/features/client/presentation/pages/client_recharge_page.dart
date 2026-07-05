import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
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
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/utils/responsive_helper.dart';
import '../../../../core/widgets/recharge_receipt_widget.dart';

const String _kDrebaWhatsAppNumber = '22787776776';

class ClientRechargePage extends StatefulWidget {
  const ClientRechargePage({super.key});

  @override
  State<ClientRechargePage> createState() => _ClientRechargePageState();
}

class _ClientRechargePageState extends State<ClientRechargePage> {
  final _codeController = TextEditingController();
  final _storageService = StorageService();
  final _firestore = FirestoreService();

  String? _clientId;
  String? _clientName;
  String? _clientPhone;
  double _currentBalance = 0.0;
  double? _selectedAmount;
  bool _isLoading = false;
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
    _loadSession(); // appelle _loadBalance() une fois la session prête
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
    final phoneE164 = await SessionService.getClientPhoneE164();
    if (phoneE164 == null) {
      if (mounted) AppNavigationHelper.openClientLogin(context);
      return;
    }
    final phone8 =
        phoneE164.replaceAll('+227', '').replaceAll(RegExp(r'\D'), '');
    if (phone8.length != 8) {
      if (mounted) AppNavigationHelper.openClientLogin(context);
      return;
    }
    final name = await SessionService.getClientName();
    if (mounted) {
      setState(() {
        _clientId = phone8;
        _clientName = name ?? 'Client';
        _clientPhone = phone8;
      });
      await _loadBalance();
    }
  }

  Future<void> _loadBalance() async {
    if (_clientId == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      await WalletService.ensureClientWallet(_clientId!);
      final balance = await WalletService.getClientBalance(_clientId!);
      if (mounted) {
        setState(() {
          _currentBalance = balance;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Erreur chargement solde client: $e');
      if (mounted) setState(() => _isLoading = false);
    }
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
    final name = _clientName ?? 'Client';
    final phone = _clientPhone ?? '';
    final message = 'Bonjour, je suis *$name*, client Taxi DREBA. '
        'Je souhaite recharger mon portefeuille de *${amountInt.toString()} FCFA*. '
        'Mon numéro: $phone';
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
    if (_clientId == null) return;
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
      final result = await RechargeService.processRechargeForClient(
        clientId: _clientId!,
        rawInput: rawInput,
      );

      if (mounted) {
        if (result.success) {
          SoundService().playRechargeSuccess();
          AppAnalyticsService.logPaymentCompleted(
            role: 'client',
            method: 'wallet',
            value: result.amount,
          );
          final balanceBefore = _currentBalance;
          final balanceAfter = result.newBalance ?? _currentBalance;
          setState(() {
            _currentBalance = balanceAfter;
            _codeController.clear();
            _selectedAmount = null;
            _useCustomAmount = false;
            _customAmountController.clear();
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '✅ Recharge réussie ! Montant: ${result.amount?.toStringAsFixed(0) ?? '0'} FCFA',
              ),
              backgroundColor: AppTheme.accentGold,
              duration: const Duration(seconds: 2),
            ),
          );
          if (context.mounted) {
            await RechargeReceiptWidget.showReceiptDialog(
              context,
              data: RechargeReceiptData(
                userName: _clientName ?? 'Client',
                amount: result.amount ?? 0,
                balanceBefore: balanceBefore,
                balanceAfter: balanceAfter,
                paymentMethod: 'Code de transaction',
                dateTime: DateTime.now(),
                deductions: [],
                isDriver: false,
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
    if (_clientId == null || _clientId!.isEmpty) return;
    if (_receiptFile == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ajoutez un reçu (photo ou PDF).')),
      );
      return;
    }

    if (!mounted) return;
    setState(() => _isUploadingReceipt = true);
    try {
      OcrReceiptResult ocrResult;
      if (kIsWeb) {
        ocrResult = OcrReceiptResult(
          amount: null,
          drebaValid: false,
          errorMessage:
              'La lecture automatique du reçu n\'est pas disponible sur le web. Utilisez l\'application mobile.',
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
      final amount = ocrResult.amount;
      if (amount == null || amount < 500) {
        if (mounted) {
          setState(() => _isUploadingReceipt = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(ocrResult.errorMessage ?? 'Reçu illisible : montant non détecté.'),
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

      final phoneE164 = await SessionService.getClientPhoneE164();
      if (phoneE164 == null || phoneE164.isEmpty) {
        throw Exception('Session client introuvable');
      }
      final fileName = _sanitizeFileName(_receiptFileName ?? 'recu');
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final ext = _receiptType == 'pdf' && !fileName.toLowerCase().endsWith('.pdf')
          ? '.pdf'
          : '';
      final path = 'rechargeReceipts/${_clientId!}/${timestamp}_$fileName$ext';
      final receiptUrl = await _storageService.uploadXFile(
        _receiptFile!,
        path,
      );

      final clientName = _clientName ?? 'Client';
      final clientPhone = _clientPhone ?? _clientId ?? '';
      final requestId = await _firestore.createRechargeReceiptRequest(
        clientId: _clientId!,
        clientName: clientName,
        clientPhone: clientPhone,
        clientPhoneE164: phoneE164,
        amount: amount,
        method: _receiptMethod,
        receiptUrl: receiptUrl,
        receiptFileName: fileName,
        receiptType: _receiptType,
        receiptHash: receiptHash,
      );

      final extractedAmount = await _shouldAutoApproveReceipt(amount);
      if (extractedAmount != null) {
        final approved = await _firestore.autoApproveRechargeReceipt(
          requestId: requestId,
          clientId: _clientId!,
          amount: extractedAmount,
          method: _receiptMethod,
          receiptHash: receiptHash,
        );
        if (approved && mounted) {
          final balanceBefore = _currentBalance;
          await _loadBalance();
          if (mounted) {
            SoundService().playRechargeSuccess();
            AppAnalyticsService.logPaymentCompleted(
              role: 'client',
              method: _receiptMethod,
              value: extractedAmount,
            );
            await _firestore.addClientNotification(
              clientPhoneE164: phoneE164,
              title: 'Recharge approuvée',
              message:
                  'Votre recharge ${_receiptMethod.toUpperCase()} de ${extractedAmount.toStringAsFixed(0)} FCFA a été validée.',
              type: 'recharge_status',
            );
            await RechargeReceiptWidget.showReceiptDialog(
              context,
              data: RechargeReceiptData(
                userName: _clientName ?? 'Client',
                amount: extractedAmount,
                balanceBefore: balanceBefore,
                balanceAfter: _currentBalance,
                paymentMethod: 'Reçu ${_receiptMethod.toUpperCase()}',
                dateTime: DateTime.now(),
                deductions: [],
                isDriver: false,
              ),
            );
          }
        }
        if (!approved && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Ce reçu a déjà été utilisé par une autre demande.',
              ),
              backgroundColor: AppTheme.errorRed,
            ),
          );
        }
        if (approved && !mounted) {
          SoundService().playRechargeSuccess();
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
            content: Text(extractedAmount != null
                ? 'Recharge validée. Montant crédité: ${extractedAmount.toStringAsFixed(0)} FCFA.'
                : 'Reçu envoyé. Réf: $requestId. Validation manuelle en cours.'),
            backgroundColor:
                extractedAmount != null ? AppTheme.successGreen : AppTheme.accentGold,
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

  /// Calcule le hash du reçu pour éviter la réutilisation.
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

  /// Retourne le montant à créditer si OCR valide (Dréba présent + montant détecté).
  Future<double?> _shouldAutoApproveReceipt(double amountFromOcr) async {
    if (_receiptFile == null) return null;
    final bytes = await _receiptFile!.readAsBytes();
    if (bytes.length < 5 * 1024) return null;
    if (!['nita', 'amana'].contains(_receiptMethod)) return null;
    if (amountFromOcr >= 500 && amountFromOcr <= 500000) return amountFromOcr;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(
                    ResponsiveHelper.horizontalPadding(context)),
                child: RepaintBoundary(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 16),
                      _buildBalanceCard(),
                      const SizedBox(height: 20),
                      _buildOption3Receipt(),
                      const SizedBox(height: 16),
                      _buildOption2Code(),
                      const SizedBox(height: 16),
                      _buildOption1WhatsApp(),
                      const SizedBox(height: 24),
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
    final horizontalPadding = ResponsiveHelper.horizontalPadding(context);
    final iconSize = ResponsiveHelper.iconSize(context);
    final titleSize = ResponsiveHelper.titleFontSize(context);
    final bgColor = isDark ? AppTheme.darkSurfaceContainer : Colors.white;
    final titleColor = theme.colorScheme.onSurface;

    return Container(
      padding: EdgeInsets.fromLTRB(horizontalPadding, 16, horizontalPadding, 12),
      decoration: BoxDecoration(
        color: bgColor,
        boxShadow: isDark ? null : ResponsiveHelper.cardShadows(context),
        border: isDark ? const Border(bottom: BorderSide(color: AppTheme.darkBorder)) : null,
      ),
      child: Row(
        children: [
          IconButton(
            icon: Icon(Icons.arrow_back, color: titleColor, size: iconSize),
            onPressed: () => context.pop(),
          ),
          Expanded(
            child: Text(
              'Recharger mon portefeuille',
              style: GoogleFonts.poppins(
                fontSize: titleSize * 1.1,
                fontWeight: FontWeight.w700,
                color: titleColor,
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
    final clientId = _clientId;
    if (clientId == null) {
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
      stream: WalletService.watchClientBalance(clientId),
      builder: (context, snapshot) {
        final balance = snapshot.data ?? 0.0;
        final isLoading = snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData;
        final isNegative = balance < 0;
        final accentColor = isNegative ? AppTheme.errorRed : AppTheme.accentGold;
        return Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                accentColor.withOpacity(0.15),
                accentColor.withOpacity(0.05),
              ],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: accentColor.withOpacity(0.3)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isNegative ? 'Montant dû' : 'Solde actuel',
                    style: GoogleFonts.poppins(
                        fontSize: 14, color: secondaryColor),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    isLoading
                        ? 'Chargement...'
                        : '${isNegative ? '-' : ''}${balance.abs().toStringAsFixed(0)} FCFA',
                    style: GoogleFonts.poppins(
                      fontSize: 32,
                      fontWeight: FontWeight.w700,
                      color: accentColor,
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.history),
                    onPressed: () {
                      HapticFeedbackHelper.light();
                      context.push('/client-wallet-flux');
                    },
                    color: accentColor,
                    tooltip: 'Historique des transactions',
                  ),
                  IconButton(
                    icon: _isLoading
                        ? SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: accentColor,
                            ),
                          )
                        : const Icon(Icons.refresh),
                    onPressed: _isLoading ? null : _loadBalance,
                    color: accentColor,
                    tooltip: 'Actualiser',
                  ),
                ],
              ),
            ],
          ),
        );
      },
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
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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
                  hintText: 'Autre montant (500 - 500 000)',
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
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey300;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '3. WhatsApp',
            style: GoogleFonts.poppins(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: onSurface,
            ),
          ),
          const SizedBox(height: 12),
          _buildAmountSelector(),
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
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey300;
    final fillColor = isDark ? AppTheme.darkSurfaceContainer : AppTheme.grey50;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '2. Code Dréba',
            style: GoogleFonts.poppins(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: onSurface,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _codeController,
            decoration: InputDecoration(
              hintText: 'Ex: DREBA-ABCD-EFGH-IJKL',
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
                      'Recharger',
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
    final fileLabel = _receiptFileName ?? '';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '1. Reçu NITA/AMANA',
            style: GoogleFonts.poppins(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurface,
            ),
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
                onPressed:
                    _isUploadingReceipt ? null : () => _pickReceiptImage(ImageSource.camera),
                icon: const Icon(Icons.photo_camera_outlined, size: 18),
                label: const Text('Caméra'),
              ),
              OutlinedButton.icon(
                onPressed:
                    _isUploadingReceipt ? null : () => _pickReceiptImage(ImageSource.gallery),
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
          if (hasFile) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
                    color:
                        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      fileLabel,
                      style: GoogleFonts.poppins(
                        fontSize: 13,
                        color: isDark
                            ? AppTheme.darkTextSecondary
                            : AppTheme.grey700,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    onPressed: () => setState(() {
                      _receiptFile = null;
                      _receiptFileName = null;
                      _receiptType = 'image';
                    }),
                    icon: const Icon(Icons.close, size: 18),
                    color:
                        isDark ? AppTheme.darkTextTertiary : AppTheme.grey500,
                  ),
                ],
              ),
            ),
          ],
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
}
