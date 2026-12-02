import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

/// Camera au format 1:1. Retourne le chemin de la photo (ou null).
class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});
  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  CameraController? _c;
  String? _err;
  bool _busy = false;
  bool _flashOn = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final cams = await availableCameras();
      final cam = cams.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cams.first,
      );
      final c = CameraController(
        cam,
        ResolutionPreset.veryHigh,
        enableAudio: false,
      );
      await c.initialize();
      try {
        await c.setFlashMode(FlashMode.off);
      } catch (_) {}
      if (!mounted) return;
      setState(() => _c = c);
    } catch (e) {
      if (mounted) setState(() => _err = '$e');
    }
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  Future<void> _shoot() async {
    final c = _c;
    if (c == null || _busy) return;
    setState(() => _busy = true);
    try {
      final f = await c.takePicture();
      if (mounted) Navigator.pop(context, f.path);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Photo impossible : $e')));
      }
    }
  }

  Future<void> _toggleFlash() async {
    final c = _c;
    if (c == null) return;
    final next = !_flashOn;
    try {
      await c.setFlashMode(next ? FlashMode.torch : FlashMode.off);
      if (mounted) setState(() => _flashOn = next);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Le flash n’est pas disponible sur cet appareil.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Scanner la fiche (1:1)'),
        actions: [
          IconButton(
            tooltip: _flashOn ? 'Éteindre le flash' : 'Allumer le flash',
            onPressed: c == null ? null : _toggleFlash,
            icon: Icon(_flashOn ? Icons.flash_on : Icons.flash_off),
          ),
        ],
      ),
      body: _err != null
          ? Center(
              child: Text(_err!, style: const TextStyle(color: Colors.white)),
            )
          : c == null
          ? const Center(child: CircularProgressIndicator())
          : LayoutBuilder(
              builder: (context, cons) {
                final s = cons.maxWidth;
                final ps = c.value.previewSize!; // paysage : largeur > hauteur
                return Column(
                  children: [
                    SizedBox(
                      width: s,
                      height: s,
                      child: Stack(
                        children: [
                          ClipRect(
                            child: SizedBox(
                              width: s,
                              height: s,
                              child: FittedBox(
                                fit: BoxFit.cover,
                                clipBehavior: Clip.hardEdge,
                                child: SizedBox(
                                  width: ps.height,
                                  height: ps.width,
                                  child: CameraPreview(c),
                                ),
                              ),
                            ),
                          ),
                          const Positioned.fill(
                            child: IgnorePointer(
                              child: CustomPaint(painter: _FramePainter()),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text(
                        'Placez la fiche bien a plat, QR en haut, les 4 carres noirs dans les coins du cadre.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white70),
                      ),
                    ),
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 24),
                      child: FloatingActionButton.large(
                        onPressed: _busy ? null : _shoot,
                        child: _busy
                            ? const CircularProgressIndicator()
                            : const Icon(Icons.camera_alt),
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }
}

class _FramePainter extends CustomPainter {
  const _FramePainter();
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Colors.greenAccent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    final m = size.width * 0.02;
    final l = size.width * 0.12;
    final w = size.width, h = size.height;
    // 4 coins
    canvas.drawLine(Offset(m, m), Offset(m + l, m), p);
    canvas.drawLine(Offset(m, m), Offset(m, m + l), p);
    canvas.drawLine(Offset(w - m, m), Offset(w - m - l, m), p);
    canvas.drawLine(Offset(w - m, m), Offset(w - m, m + l), p);
    canvas.drawLine(Offset(m, h - m), Offset(m + l, h - m), p);
    canvas.drawLine(Offset(m, h - m), Offset(m, h - m - l), p);
    canvas.drawLine(Offset(w - m, h - m), Offset(w - m - l, h - m), p);
    canvas.drawLine(Offset(w - m, h - m), Offset(w - m, h - m - l), p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
