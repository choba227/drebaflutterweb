import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:permission_handler/permission_handler.dart';
import '../theme/app_theme.dart';
import '../utils/haptic_feedback_helper.dart';

/// Widget pour scanner les QR codes NITA et AMANA, avec fallback saisie manuelle.
class QrCodeScannerWidget extends StatefulWidget {
  final String paymentMethod; // 'nita' or 'amana'
  final Function(String qrCodeData) onScanned;
  final VoidCallback? onCancel;

  const QrCodeScannerWidget({
    super.key,
    required this.paymentMethod,
    required this.onScanned,
    this.onCancel,
  });

  @override
  State<QrCodeScannerWidget> createState() => _QrCodeScannerWidgetState();
}

class _QrCodeScannerWidgetState extends State<QrCodeScannerWidget> {
  late final MobileScannerController _controller;
  bool _isProcessing = false;
  bool _cameraReady = false;
  bool _cameraError = false;
  bool _showManualEntry = false;
  final TextEditingController _manualController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _controller = MobileScannerController(
      detectionSpeed: DetectionSpeed.normal,
      facing: CameraFacing.back,
      torchEnabled: false,
      returnImage: false,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _requestCameraAndStart());
  }

  Future<void> _requestCameraAndStart() async {
    if (kIsWeb) {
      if (mounted) setState(() { _cameraReady = true; });
      return;
    }
    try {
      final status = await Permission.camera.request();
      if (!mounted) return;
      if (status.isGranted) {
        setState(() { _cameraReady = true; _cameraError = false; });
      } else {
        setState(() { _cameraError = true; });
      }
    } catch (e) {
      if (mounted) setState(() { _cameraError = true; });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _manualController.dispose();
    super.dispose();
  }

  void _handleBarcode(BarcodeCapture barcodeCapture) {
    if (_isProcessing) return;

    final barcodes = barcodeCapture.barcodes;
    if (barcodes.isEmpty) return;

    final qrCode = barcodes.first.rawValue;
    if (qrCode == null || qrCode.isEmpty) return;

    setState(() => _isProcessing = true);
    HapticFeedbackHelper.success();

    _controller.stop();

    final isValid = _validateQrCode(qrCode);
    if (isValid) {
      widget.onScanned(qrCode);
    } else {
      setState(() => _isProcessing = false);
      _controller.start();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'QR code invalide. Utilisez le QR ${widget.paymentMethod.toUpperCase()} du chauffeur ou saisissez le code.',
            ),
            backgroundColor: AppTheme.errorRed,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  void _submitManualCode() {
    final code = _manualController.text.trim();
    if (code.isEmpty) return;
    final isValid = _validateQrCode(code);
    if (isValid) {
      HapticFeedbackHelper.success();
      widget.onScanned(code);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Code invalide. Vérifiez le format ${widget.paymentMethod.toUpperCase()}.'),
          backgroundColor: AppTheme.errorRed,
        ),
      );
    }
  }

  bool _validateQrCode(String qrCode) {
    // Valider que le QR code contient des informations NITA ou AMANA
    final upperCode = qrCode.toUpperCase();
    
    if (widget.paymentMethod == 'nita') {
      // Format NITA : peut contenir MYNITA, numéro de compte, etc.
      return upperCode.contains('MYNITA') || 
             upperCode.contains('NITA') ||
             RegExp(r'^[A-Z0-9]{10,20}$').hasMatch(qrCode);
    } else if (widget.paymentMethod == 'amana') {
      // Format AMANA : peut contenir AMANA, AMANATA, numéro de compte, etc.
      return upperCode.contains('AMANA') || 
             upperCode.contains('AMANATA') ||
             RegExp(r'^[A-Z0-9]{10,20}$').hasMatch(qrCode);
    }
    
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final paymentName = widget.paymentMethod.toUpperCase();

    if (_showManualEntry) {
      return Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            onPressed: () => setState(() => _showManualEntry = false),
          ),
          title: Text(
            'Code $paymentName',
            style: GoogleFonts.poppins(color: Colors.white, fontWeight: FontWeight.w600),
          ),
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Saisissez le code $paymentName du chauffeur',
                  style: GoogleFonts.poppins(color: Colors.white70, fontSize: 14),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _manualController,
                  style: GoogleFonts.poppins(color: Colors.white, fontSize: 16),
                  decoration: InputDecoration(
                    hintText: 'Ex: MYNITA123... ou code compte',
                    hintStyle: GoogleFonts.poppins(color: Colors.white38),
                    filled: true,
                    fillColor: Colors.white12,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onSubmitted: (_) => _submitManualCode(),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _submitManualCode,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.accentGold,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: const Text('Valider'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_cameraError || !_cameraReady) {
      return Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          leading: IconButton(
            icon: const Icon(Icons.close, color: Colors.white),
            onPressed: () {
              if (widget.onCancel != null) {
                widget.onCancel!();
              } else {
                Navigator.of(context).pop();
              }
            },
          ),
          title: Text(
            'QR Code $paymentName',
            style: GoogleFonts.poppins(color: Colors.white, fontWeight: FontWeight.w600),
          ),
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (!_cameraReady && !_cameraError)
                  const CircularProgressIndicator(color: AppTheme.accentGold),
                if (_cameraError || (!_cameraReady && _cameraError == false)) ...[
                  Icon(Icons.camera_alt_outlined, size: 64, color: Colors.white54),
                  const SizedBox(height: 16),
                  Text(
                    _cameraError
                        ? 'Accès caméra refusé ou indisponible.\nUtilisez la saisie manuelle.'
                        : 'Préparation de la caméra...',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.poppins(color: Colors.white70, fontSize: 14),
                  ),
                  const SizedBox(height: 24),
                  TextButton.icon(
                    onPressed: () => setState(() => _showManualEntry = true),
                    icon: const Icon(Icons.edit, color: AppTheme.accentGold, size: 20),
                    label: Text(
                      'Saisir le code manuellement',
                      style: GoogleFonts.poppins(color: AppTheme.accentGold, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white),
          onPressed: () {
            HapticFeedbackHelper.selection();
            _controller.stop();
            if (widget.onCancel != null) {
              widget.onCancel!();
            } else {
              Navigator.of(context).pop();
            }
          },
        ),
        title: Text(
          'Scanner QR $paymentName',
          style: GoogleFonts.poppins(color: Colors.white, fontWeight: FontWeight.w600),
        ),
        actions: [
          TextButton(
            onPressed: () => setState(() => _showManualEntry = true),
            child: Text(
              'Saisie manuelle',
              style: GoogleFonts.poppins(color: AppTheme.accentGold, fontSize: 12),
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: _handleBarcode,
          ),
          Positioned.fill(
            child: Column(
              children: [
                const Spacer(),
                Container(
                  margin: const EdgeInsets.all(24),
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.qr_code_scanner, color: AppTheme.accentGold, size: 48),
                      const SizedBox(height: 16),
                      Text(
                        'Scannez le QR code $paymentName du chauffeur',
                        style: GoogleFonts.poppins(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Ou utilisez « Saisie manuelle » si la caméra ne fonctionne pas',
                        style: GoogleFonts.poppins(color: Colors.white70, fontSize: 12),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 40),
              ],
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              ignoring: true,
              child: CustomPaint(painter: _ScanOverlayPainter()),
            ),
          ),
          if (_isProcessing)
            Positioned.fill(
              child: Container(
                color: Colors.black54,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(color: AppTheme.accentGold),
                      const SizedBox(height: 16),
                      Text(
                        'Traitement...',
                        style: GoogleFonts.poppins(color: Colors.white, fontSize: 16),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Painter pour dessiner le cadre de scan
class _ScanOverlayPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    final scanAreaSize = size.width * 0.7;
    final left = (size.width - scanAreaSize) / 2;
    final top = (size.height - scanAreaSize) / 2;
    final rect = Rect.fromLTWH(left, top, scanAreaSize, scanAreaSize);

    // Dessiner le cadre
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(16)),
      paint,
    );

    // Dessiner les coins
    const cornerLength = 30.0;
    const cornerWidth = 4.0;
    final cornerPaint = Paint()
      ..color = AppTheme.accentGold
      ..style = PaintingStyle.stroke
      ..strokeWidth = cornerWidth;

    // Coin supérieur gauche
    canvas.drawLine(
      Offset(left, top + cornerLength),
      Offset(left, top),
      cornerPaint,
    );
    canvas.drawLine(
      Offset(left, top),
      Offset(left + cornerLength, top),
      cornerPaint,
    );

    // Coin supérieur droit
    canvas.drawLine(
      Offset(left + scanAreaSize - cornerLength, top),
      Offset(left + scanAreaSize, top),
      cornerPaint,
    );
    canvas.drawLine(
      Offset(left + scanAreaSize, top),
      Offset(left + scanAreaSize, top + cornerLength),
      cornerPaint,
    );

    // Coin inférieur gauche
    canvas.drawLine(
      Offset(left, top + scanAreaSize - cornerLength),
      Offset(left, top + scanAreaSize),
      cornerPaint,
    );
    canvas.drawLine(
      Offset(left, top + scanAreaSize),
      Offset(left + cornerLength, top + scanAreaSize),
      cornerPaint,
    );

    // Coin inférieur droit
    canvas.drawLine(
      Offset(left + scanAreaSize - cornerLength, top + scanAreaSize),
      Offset(left + scanAreaSize, top + scanAreaSize),
      cornerPaint,
    );
    canvas.drawLine(
      Offset(left + scanAreaSize, top + scanAreaSize - cornerLength),
      Offset(left + scanAreaSize, top + scanAreaSize),
      cornerPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
