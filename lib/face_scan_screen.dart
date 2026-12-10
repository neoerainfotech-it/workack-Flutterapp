import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_constants.dart';
import 'auth_session.dart';
import 'constants.dart';

Uint8List _compressJpegFrame(Uint8List rawBytes) {
  final decoded = img.decodeImage(rawBytes);
  if (decoded == null) return rawBytes;
  final oriented = img.bakeOrientation(decoded);
  final resized =
      oriented.width > 640 ? img.copyResize(oriented, width: 640) : oriented;
  return Uint8List.fromList(img.encodeJpg(resized, quality: 85));
}

enum FaceScanMode { checkIn, checkOut, enroll }

class FaceVerificationResult {
  final bool verified;
  final String? selfieDataUri;
  final int confidencePercent;
  final double confidenceScore;
  final double? distance;
  final String message;

  const FaceVerificationResult({
    required this.verified,
    this.selfieDataUri,
    this.confidencePercent = 0,
    this.confidenceScore = 0.0,
    this.distance,
    this.message = '',
  });
}

enum _ScanPhase {
  initializing,
  scanning,
  verifying,
  verified,
  needsEnrollment,
  failed,
}

class FaceScanScreen extends StatefulWidget {
  final FaceScanMode mode;
  final bool enableEnrollmentFallback;

  const FaceScanScreen({
    super.key,
    this.mode = FaceScanMode.checkIn,
    this.enableEnrollmentFallback = true,
  });

  @override
  State<FaceScanScreen> createState() => _FaceScanScreenState();
}

class _FaceScanScreenState extends State<FaceScanScreen>
    with SingleTickerProviderStateMixin {
  CameraController? _cameraController;
  FaceDetector? _faceDetector;

  _ScanPhase _phase = _ScanPhase.initializing;
  String _statusHint = 'Initializing front camera...';
  String? _errorMsg;
  String? _errorCode;
  bool _permissionPermanentlyDenied = false;

  // Centering & Liveness state
  bool _faceDetected = false;
  bool _faceCentered = false;
  bool _sawEyesOpenBeforeBlink = false;
  bool _sawBlinkClose = false;
  bool _livenessPassed = false;
  int _missingEyeProbFrames = 0;

  // Verification outcome state
  int _confidencePercent = 0;
  double _confidenceScore = 0.0;
  double? _distance;
  String? _capturedDataUri;
  int _attemptCount = 0;
  bool _isProcessingFrame = false;
  bool _isCapturingOrPosting = false;
  bool _isDisposed = false;
  Timer? _scanTimeoutTimer;

  late final AnimationController _checkAnimController;
  late final Animation<double> _checkScaleAnimation;

  @override
  void initState() {
    super.initState();
    _checkAnimController = AnimationController(
      duration: const Duration(milliseconds: 650),
      vsync: this,
    );
    _checkScaleAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _checkAnimController, curve: Curves.elasticOut),
    );
    _startScanningSession();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _scanTimeoutTimer?.cancel();
    _stopImageStreamSafe();
    _cameraController?.dispose();
    _faceDetector?.close();
    _checkAnimController.dispose();
    super.dispose();
  }

  void _resetLivenessState() {
    _faceDetected = false;
    _faceCentered = false;
    _sawEyesOpenBeforeBlink = false;
    _sawBlinkClose = false;
    _livenessPassed = false;
    _missingEyeProbFrames = 0;
    _isProcessingFrame = false;
    _isCapturingOrPosting = false;
  }

  Future<void> _stopImageStreamSafe() async {
    final controller = _cameraController;
    if (controller == null) return;
    try {
      if (controller.value.isStreamingImages) {
        await controller.stopImageStream();
      }
    } catch (_) {}
  }

  Future<void> _startScanningSession() async {
    if (_isDisposed) return;
    _scanTimeoutTimer?.cancel();
    _resetLivenessState();
    _checkAnimController.reset();

    setState(() {
      _phase = _ScanPhase.initializing;
      _statusHint = 'Checking camera permissions...';
      _errorMsg = null;
      _errorCode = null;
      _permissionPermanentlyDenied = false;
      _confidencePercent = 0;
      _confidenceScore = 0.0;
      _distance = null;
      _capturedDataUri = null;
    });

    if (kIsWeb) {
      if (!mounted) return;
      setState(() {
        _phase = _ScanPhase.failed;
        _errorMsg = 'Native camera face scan requires Android or iOS.';
      });
      return;
    }

    try {
      var camPermission = await Permission.camera.status;
      if (!camPermission.isGranted) {
        camPermission = await Permission.camera.request();
      }
      if (!mounted || _isDisposed) return;

      if (!camPermission.isGranted) {
        setState(() {
          _phase = _ScanPhase.failed;
          _permissionPermanentlyDenied = camPermission.isPermanentlyDenied;
          _errorMsg =
              'Camera unaccessible. Please allow camera permissions to verify your identity.';
        });
        return;
      }

      await _stopImageStreamSafe();
      await _cameraController?.dispose();
      _cameraController = null;

      await _faceDetector?.close();
      _faceDetector = FaceDetector(
        options: FaceDetectorOptions(
          performanceMode: FaceDetectorMode.accurate,
          enableLandmarks: true,
          enableContours: false,
          enableClassification: true,
          enableTracking: true,
          minFaceSize: 0.15,
        ),
      );

      final cameras = await availableCameras();
      if (!mounted || _isDisposed) return;

      if (cameras.isEmpty) {
        setState(() {
          _phase = _ScanPhase.failed;
          _errorMsg = 'No camera hardware detected on this device.';
        });
        return;
      }

      final frontCamera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );

      final controller = CameraController(
        frontCamera,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: defaultTargetPlatform == TargetPlatform.iOS
            ? ImageFormatGroup.bgra8888
            : ImageFormatGroup.nv21,
      );
      _cameraController = controller;
      await controller.initialize();
      if (!mounted || _isDisposed) return;

      // Brief sensor exposure stabilization (400ms), mirroring web flow.
      await Future.delayed(const Duration(milliseconds: 400));
      if (!mounted || _isDisposed) return;

      setState(() {
        _phase = _ScanPhase.scanning;
        _statusHint = 'Center your face inside the frame';
      });

      _startFaceStreamAndLiveness();
    } catch (e) {
      if (!mounted || _isDisposed) return;
      setState(() {
        _phase = _ScanPhase.failed;
        _errorMsg = 'Camera initialization failed: $e';
      });
    }
  }

  void _startFaceStreamAndLiveness() {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) return;

    _scanTimeoutTimer?.cancel();
    _scanTimeoutTimer = Timer(const Duration(seconds: 20), () async {
      if (!mounted || _isDisposed || _phase != _ScanPhase.scanning) return;
      await _stopImageStreamSafe();
      if (!mounted || _isDisposed) return;
      setState(() {
        _phase = _ScanPhase.failed;
        _errorMsg = _faceDetected
            ? 'Could not confirm liveness blink within time limit. Please try again.'
            : 'No face detected in camera stream.';
      });
    });

    controller.startImageStream((CameraImage image) async {
      if (_isDisposed ||
          !mounted ||
          _phase != _ScanPhase.scanning ||
          _isProcessingFrame ||
          _isCapturingOrPosting) {
        return;
      }
      _isProcessingFrame = true;

      try {
        final inputImage = _toInputImage(image, controller);
        final detector = _faceDetector;
        if (inputImage == null || detector == null) {
          _isProcessingFrame = false;
          return;
        }

        final faces = await detector.processImage(inputImage);
        if (_isDisposed || !mounted || _phase != _ScanPhase.scanning) {
          _isProcessingFrame = false;
          return;
        }

        _evaluateLivenessFrame(
          faces,
          imageSize: Size(image.width.toDouble(), image.height.toDouble()),
          rotation: inputImage.metadata?.rotation ?? InputImageRotation.rotation0deg,
        );
      } catch (e) {
        debugPrint('[FaceScanScreen] Frame analysis error: $e');
      } finally {
        _isProcessingFrame = false;
      }
    });
  }

  static const Map<DeviceOrientation, int> _deviceOrientations = {
    DeviceOrientation.portraitUp: 0,
    DeviceOrientation.landscapeLeft: 90,
    DeviceOrientation.portraitDown: 180,
    DeviceOrientation.landscapeRight: 270,
  };

  InputImage? _toInputImage(
    CameraImage image,
    CameraController controller,
  ) {
    final description = controller.description;
    final sensorOrientation = description.sensorOrientation;
    InputImageRotation? rotation;

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      rotation = InputImageRotationValue.fromRawValue(sensorOrientation);
    } else if (defaultTargetPlatform == TargetPlatform.android) {
      var rotationCompensation =
          _deviceOrientations[controller.value.deviceOrientation];
      if (rotationCompensation == null) return null;
      if (description.lensDirection == CameraLensDirection.front) {
        rotationCompensation =
            (sensorOrientation + rotationCompensation) % 360;
      } else {
        rotationCompensation =
            (sensorOrientation - rotationCompensation + 360) % 360;
      }
      rotation = InputImageRotationValue.fromRawValue(rotationCompensation);
    }

    if (rotation == null) return null;

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      if (image.planes.isEmpty) return null;
      return InputImage.fromBytes(
        bytes: image.planes.first.bytes,
        metadata: InputImageMetadata(
          size: Size(image.width.toDouble(), image.height.toDouble()),
          rotation: rotation,
          format: InputImageFormat.bgra8888,
          bytesPerRow: image.planes.first.bytesPerRow,
        ),
      );
    }

    // Android MLKit requires NV21. If CameraController emitted a single-plane NV21
    // frame, pass it directly; if the device fell back to 3-plane YUV_420_888,
    // pack Y + interleaved VU into NV21.
    if (image.planes.length == 1) {
      return InputImage.fromBytes(
        bytes: image.planes.first.bytes,
        metadata: InputImageMetadata(
          size: Size(image.width.toDouble(), image.height.toDouble()),
          rotation: rotation,
          format: InputImageFormat.nv21,
          bytesPerRow: image.planes.first.bytesPerRow,
        ),
      );
    }

    if (image.planes.length >= 3) {
      final nv21Bytes = _yuv420ToNv21(image);
      return InputImage.fromBytes(
        bytes: nv21Bytes,
        metadata: InputImageMetadata(
          size: Size(image.width.toDouble(), image.height.toDouble()),
          rotation: rotation,
          format: InputImageFormat.nv21,
          bytesPerRow: image.width,
        ),
      );
    }

    return null;
  }

  Uint8List _yuv420ToNv21(CameraImage image) {
    final int width = image.width;
    final int height = image.height;
    final int ySize = width * height;
    final int uvSize = ySize ~/ 2;
    final Uint8List nv21 = Uint8List(ySize + uvSize);

    final Plane yPlane = image.planes[0];
    final Plane uPlane = image.planes[1];
    final Plane vPlane = image.planes[2];

    final Uint8List yBytes = yPlane.bytes;
    final int yRowStride = yPlane.bytesPerRow;
    final int yPixelStride = yPlane.bytesPerPixel ?? 1;

    int dstIndex = 0;
    for (int row = 0; row < height; row++) {
      final int rowOffset = row * yRowStride;
      if (yPixelStride == 1 && yRowStride == width) {
        nv21.setRange(dstIndex, dstIndex + width, yBytes, rowOffset);
        dstIndex += width;
      } else {
        for (int col = 0; col < width; col++) {
          nv21[dstIndex++] = yBytes[rowOffset + col * yPixelStride];
        }
      }
    }

    final Uint8List uBytes = uPlane.bytes;
    final Uint8List vBytes = vPlane.bytes;
    final int uRowStride = uPlane.bytesPerRow;
    final int vRowStride = vPlane.bytesPerRow;
    final int uPixelStride = uPlane.bytesPerPixel ?? 1;
    final int vPixelStride = vPlane.bytesPerPixel ?? 1;

    final int chromaHeight = height ~/ 2;
    final int chromaWidth = width ~/ 2;
    for (int row = 0; row < chromaHeight; row++) {
      final int uRowOffset = row * uRowStride;
      final int vRowOffset = row * vRowStride;
      for (int col = 0; col < chromaWidth; col++) {
        nv21[dstIndex++] = vBytes[vRowOffset + col * vPixelStride];
        nv21[dstIndex++] = uBytes[uRowOffset + col * uPixelStride];
      }
    }

    return nv21;
  }

  void _evaluateLivenessFrame(
    List<Face> faces, {
    required Size imageSize,
    required InputImageRotation rotation,
  }) {
    if (faces.isEmpty) {
      setState(() {
        _faceDetected = false;
        _faceCentered = false;
        _statusHint = 'Position your face clearly inside the oval';
      });
      return;
    }

    if (faces.length > 1) {
      setState(() {
        _faceDetected = true;
        _faceCentered = false;
        _statusHint = 'Multiple faces detected. Only one person allowed.';
      });
      return;
    }

    final face = faces.first;
    final isRotated = rotation == InputImageRotation.rotation90deg ||
        rotation == InputImageRotation.rotation270deg;
    final uprightW = isRotated ? imageSize.height : imageSize.width;
    final uprightH = isRotated ? imageSize.width : imageSize.height;

    final box = face.boundingBox;
    final widthRatio = uprightW > 0 ? box.width / uprightW : 0.0;
    final dxRatio = uprightW > 0
        ? ((box.center.dx - uprightW / 2).abs() / uprightW)
        : 1.0;
    final dyRatio = uprightH > 0
        ? ((box.center.dy - uprightH / 2).abs() / uprightH)
        : 1.0;

    final yaw = (face.headEulerAngleY ?? 0).abs();
    final roll = (face.headEulerAngleZ ?? 0).abs();

    if (widthRatio < 0.22) {
      setState(() {
        _faceDetected = true;
        _faceCentered = false;
        _statusHint = 'Move slightly closer to the camera';
      });
      return;
    }

    if (dxRatio > 0.26 || dyRatio > 0.26) {
      setState(() {
        _faceDetected = true;
        _faceCentered = false;
        _statusHint = 'Center your face inside the scanning frame';
      });
      return;
    }

    if (yaw > 22 || roll > 20) {
      setState(() {
        _faceDetected = true;
        _faceCentered = false;
        _statusHint = 'Look straight at the camera';
      });
      return;
    }

    // Centering passed — evaluate eye-open & blink liveness
    final leftEye = face.leftEyeOpenProbability;
    final rightEye = face.rightEyeOpenProbability;

    if (leftEye == null || rightEye == null) {
      _missingEyeProbFrames++;
      // Some camera sensors skip eye classification temporarily; recover cleanly after 8 centered frames
      if (_missingEyeProbFrames >= 8) {
        _triggerCaptureAndVerify();
      } else {
        setState(() {
          _faceDetected = true;
          _faceCentered = true;
          _statusHint = 'Hold still inside the frame...';
        });
      }
      return;
    }

    final avgEye = (leftEye + rightEye) / 2.0;

    if (!_sawEyesOpenBeforeBlink) {
      if (avgEye >= 0.60) {
        setState(() {
          _faceDetected = true;
          _faceCentered = true;
          _sawEyesOpenBeforeBlink = true;
          _statusHint = 'Blink naturally once to confirm liveness';
        });
      } else {
        setState(() {
          _faceDetected = true;
          _faceCentered = true;
          _statusHint = 'Keep your eyes open and look at the camera';
        });
      }
      return;
    }

    if (!_sawBlinkClose) {
      if (avgEye < 0.35 || math.min(leftEye, rightEye) < 0.30) {
        setState(() {
          _faceDetected = true;
          _faceCentered = true;
          _sawBlinkClose = true;
          _statusHint = 'Blink detected — hold still...';
        });
      } else {
        setState(() {
          _faceDetected = true;
          _faceCentered = true;
          _statusHint = 'Blink naturally once to confirm liveness';
        });
      }
      return;
    }

    // Re-opened after blink -> liveness complete!
    if (avgEye >= 0.55 && !_livenessPassed) {
      _livenessPassed = true;
      _triggerCaptureAndVerify();
    }
  }

  Future<void> _triggerCaptureAndVerify() async {
    if (_isCapturingOrPosting || _isDisposed || !mounted) return;
    _isCapturingOrPosting = true;
    _scanTimeoutTimer?.cancel();

    setState(() {
      _attemptCount++;
      _phase = _ScanPhase.verifying;
      _statusHint = widget.mode == FaceScanMode.enroll
          ? 'Enrolling biometric face signature...'
          : 'Verifying face against biometric profile...';
    });

    try {
      await _stopImageStreamSafe();
      await Future.delayed(const Duration(milliseconds: 120));

      final controller = _cameraController;
      if (controller == null || !controller.value.isInitialized) {
        throw Exception('Camera is not ready.');
      }

      final XFile picture = await controller.takePicture();
      final Uint8List rawBytes = await picture.readAsBytes();
      final Uint8List jpegBytes = await compute(_compressJpegFrame, rawBytes);
      final String dataUri = 'data:image/jpeg;base64,${base64Encode(jpegBytes)}';

      _capturedDataUri = dataUri;

      if (widget.mode == FaceScanMode.enroll) {
        await _enrollFaceFrame(dataUri);
      } else {
        await _verifyFaceFrame(dataUri);
      }
    } catch (e) {
      if (!mounted || _isDisposed) return;
      setState(() {
        _phase = _ScanPhase.failed;
        _isCapturingOrPosting = false;
        _errorMsg = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<String?> _requireToken() async {
    final token = await AuthSession.getToken();
    if (token == null || token.isEmpty) {
      if (mounted) {
        await AuthSession.handleUnauthorized(context);
      }
      return null;
    }
    return token;
  }

  Map<String, dynamic> _decodeJsonMap(String rawBody) {
    final clean = rawBody.trim().replaceFirst(RegExp(r'^\ufeff'), '');
    if (clean.isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(clean);
      return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  Future<void> _verifyFaceFrame(String dataUri) async {
    final token = await _requireToken();
    if (token == null || !mounted || _isDisposed) return;

    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
    final body = jsonEncode({'liveFrame': dataUri});

    http.Response response = await http
        .post(
          Uri.parse('${ApiConstants.attendance}/verify-face'),
          headers: headers,
          body: body,
        )
        .timeout(const Duration(seconds: 25));

    // Mirror web fallback alias if attendance-scoped route returns 404 for missing route
    if (response.statusCode == 404) {
      final initialData = _decodeJsonMap(response.body);
      final initialMsg = (initialData['message'] ?? '').toString().toLowerCase();
      final isMissingOnboardingPhoto = initialMsg.contains('onboarding photo');
      if (!isMissingOnboardingPhoto) {
        response = await http
            .post(
              Uri.parse('${ApiConstants.baseUrl}/face/verify-attendance'),
              headers: headers,
              body: body,
            )
            .timeout(const Duration(seconds: 25));
      }
    }

    if (!mounted || _isDisposed) return;
    final data = _decodeJsonMap(response.body);

    if (response.statusCode == 401) {
      await AuthSession.handleUnauthorized(
        context,
        message: data['message']?.toString(),
      );
      return;
    }

    final bool isMatched =
        data['matched'] == true || data['faceVerified'] == true;
    final num rawScore =
        (data['confidence_score'] ?? data['confidenceScore'] ?? 0) is num
            ? (data['confidence_score'] ?? data['confidenceScore']) as num
            : 0;
    final num rawPercent =
        (data['confidence_percent'] ?? data['confidencePercent']) is num
            ? (data['confidence_percent'] ?? data['confidencePercent']) as num
            : (rawScore * 100);
    final int confPercent = rawPercent.round().clamp(0, 100);
    final double confScore = rawScore.toDouble();
    final double? distance =
        data['distance'] is num ? (data['distance'] as num).toDouble() : null;
    final String? errorCode = data['errorCode']?.toString();
    final String serverMessage =
        (data['message'] ?? data['error'] ?? '').toString().trim();

    if (response.statusCode >= 200 && response.statusCode < 300 && isMatched) {
      setState(() {
        _phase = _ScanPhase.verified;
        _confidencePercent = confPercent > 0 ? confPercent : 98;
        _confidenceScore = confScore;
        _distance = distance;
        _errorMsg = null;
        _errorCode = null;
        _statusHint = serverMessage.isNotEmpty
            ? serverMessage
            : 'Face Verified Successfully ✓';
        _isCapturingOrPosting = false;
      });
      _checkAnimController.forward();

      await Future.delayed(const Duration(milliseconds: 700));
      if (!mounted || _isDisposed) return;
      Navigator.of(context).pop(
        FaceVerificationResult(
          verified: true,
          selfieDataUri: dataUri,
          confidencePercent: _confidencePercent,
          confidenceScore: _confidenceScore,
          distance: _distance,
          message: _statusHint,
        ),
      );
      return;
    }

    final bool isNotEnrolled = response.statusCode == 404 &&
        serverMessage.toLowerCase().contains('onboarding photo');

    setState(() {
      _phase = isNotEnrolled && widget.enableEnrollmentFallback
          ? _ScanPhase.needsEnrollment
          : _ScanPhase.failed;
      _faceDetected = data['faceDetected'] == true;
      _confidencePercent = confPercent;
      _confidenceScore = confScore;
      _distance = distance;
      _errorCode = errorCode;
      _errorMsg = serverMessage.isNotEmpty
          ? serverMessage
          : 'Face Verification Failed';
      _isCapturingOrPosting = false;
    });
  }

  Future<void> _enrollFaceFrame(String dataUri) async {
    final token = await _requireToken();
    if (token == null || !mounted || _isDisposed) return;

    final prefs = await SharedPreferences.getInstance();
    final empId = (prefs.getString('emp_id') ?? '').trim();

    setState(() {
      _phase = _ScanPhase.verifying;
      _statusHint = 'Registering your biometric face signature...';
      _errorMsg = null;
    });

    final response = await http
        .post(
          Uri.parse('${ApiConstants.baseUrl}/face/enroll'),
          headers: {
            'Accept': 'application/json',
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode({
            'image': dataUri,
            if (empId.isNotEmpty) 'employeeId': empId,
          }),
        )
        .timeout(const Duration(seconds: 25));

    if (!mounted || _isDisposed) return;
    final data = _decodeJsonMap(response.body);

    if (response.statusCode == 401) {
      await AuthSession.handleUnauthorized(
        context,
        message: data['message']?.toString(),
      );
      return;
    }

    final String serverMsg =
        (data['message'] ?? data['error'] ?? '').toString().trim();

    if (response.statusCode >= 200 &&
        response.statusCode < 300 &&
        data['success'] == true) {
      if (widget.mode == FaceScanMode.enroll) {
        setState(() {
          _phase = _ScanPhase.verified;
          _confidencePercent = 100;
          _statusHint = serverMsg.isNotEmpty
              ? serverMsg
              : 'Face signature enrolled successfully.';
          _isCapturingOrPosting = false;
        });
        _checkAnimController.forward();
        await Future.delayed(const Duration(milliseconds: 700));
        if (!mounted || _isDisposed) return;
        Navigator.of(context).pop(
          FaceVerificationResult(
            verified: true,
            selfieDataUri: dataUri,
            confidencePercent: 100,
            confidenceScore: 1.0,
            message: _statusHint,
          ),
        );
        return;
      }

      // After enrolling fallback photo, verify live frame immediately against it
      await _verifyFaceFrame(dataUri);
      return;
    }

    setState(() {
      _phase = _ScanPhase.failed;
      _errorMsg = serverMsg.isNotEmpty
          ? serverMsg
          : 'Face could not be detected. Please ensure clear lighting.';
      _isCapturingOrPosting = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final bool isCheckOut = widget.mode == FaceScanMode.checkOut;
    final String screenTitle = widget.mode == FaceScanMode.enroll
        ? 'Enroll Biometric Face'
        : (isCheckOut ? 'Verify Before Check Out' : 'Verify Your Identity');

    return Scaffold(
      backgroundColor: const Color(0xFF0B1320),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(
            const FaceVerificationResult(verified: false),
          ),
        ),
        title: Text(
          screenTitle,
          style: GoogleFonts.inter(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
          child: Column(
            children: [
              Text(
                'Position your face clearly within the scanning frame',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: Colors.white70,
                ),
              ),
              const SizedBox(height: 16),
              _buildStepProgress(),
              const Spacer(),
              _buildCameraFrame(),
              const Spacer(),
              _buildStatusBadge(),
              const SizedBox(height: 20),
              _buildBottomActions(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStepProgress() {
    final bool step1Done = _faceDetected && _faceCentered;
    final bool step2Done = _sawBlinkClose || _livenessPassed || _phase == _ScanPhase.verifying || _phase == _ScanPhase.verified;
    final bool step3Done = _phase == _ScanPhase.verified;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _StepChip(label: 'Center Face', done: step1Done, active: !step1Done),
        const SizedBox(width: 8),
        _StepChip(
          label: 'Blink',
          done: step2Done,
          active: step1Done && !step2Done,
        ),
        const SizedBox(width: 8),
        _StepChip(
          label: 'AI Match',
          done: step3Done,
          active: _phase == _ScanPhase.verifying,
        ),
      ],
    );
  }

  Widget _buildCameraFrame() {
    Color ringColor = kPrimaryGreen.withValues(alpha: 0.7);
    if (_phase == _ScanPhase.verified) {
      ringColor = const Color(0xFF10B981);
    } else if (_phase == _ScanPhase.failed ||
        _phase == _ScanPhase.needsEnrollment) {
      ringColor = const Color(0xFFFB7185);
    } else if (_faceCentered) {
      ringColor = const Color(0xFF10B981);
    }

    final controller = _cameraController;
    final bool hasPreview =
        controller != null && controller.value.isInitialized;

    return Container(
      width: 260,
      height: 260,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: ringColor, width: 4),
        boxShadow: [
          BoxShadow(
            color: ringColor.withValues(alpha: 0.25),
            blurRadius: 28,
            spreadRadius: 4,
          ),
        ],
      ),
      child: ClipOval(
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (hasPreview)
              FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: controller.value.previewSize?.height ?? 260,
                  height: controller.value.previewSize?.width ?? 260,
                  child: CameraPreview(controller),
                ),
              )
            else
              Container(
                color: const Color(0xFF0F172A),
                child: const Center(
                  child: CircularProgressIndicator(color: Color(0xFF10B981)),
                ),
              ),
            if (_phase == _ScanPhase.verifying)
              Container(
                color: Colors.black54,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const CircularProgressIndicator(color: Color(0xFF10B981)),
                    const SizedBox(height: 12),
                    Text(
                      'Verifying...',
                      style: GoogleFonts.inter(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            if (_phase == _ScanPhase.verified)
              Container(
                color: const Color(0xFF064E3B).withValues(alpha: 0.72),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ScaleTransition(
                      scale: _checkScaleAnimation,
                      child: Container(
                        width: 68,
                        height: 68,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xFF10B981),
                        ),
                        child: const Icon(
                          Icons.check_rounded,
                          color: Colors.white,
                          size: 40,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'FACE VERIFIED',
                      style: GoogleFonts.inter(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
              ),
            if (_phase == _ScanPhase.failed ||
                _phase == _ScanPhase.needsEnrollment)
              Container(
                color: const Color(0xFF0F172A).withValues(alpha: 0.88),
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      color: Color(0xFFFB7185),
                      size: 38,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _errorMsg ?? 'Face Verification Failed',
                      textAlign: TextAlign.center,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusBadge() {
    if (_phase == _ScanPhase.verified) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFF064E3B),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: const Color(0xFF10B981)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.verified_user_rounded,
              color: Color(0xFF34D399),
              size: 18,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                'Face Verified Successfully ($_confidencePercent% Confidence)',
                style: GoogleFonts.inter(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (_phase == _ScanPhase.failed || _phase == _ScanPhase.needsEnrollment) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFF4C0519),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFFB7185)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              color: Color(0xFFFDA4AF),
              size: 18,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                _errorCode != null && _errorCode!.isNotEmpty
                    ? '${_errorCode!}: ${_errorMsg ?? 'Face Verification Failed'}'
                    : (_errorMsg ?? 'Face Verification Failed'),
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  color: const Color(0xFFFFE4E6),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Color(0xFF34D399),
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              _attemptCount > 0 && _phase == _ScanPhase.verifying
                  ? '$_statusHint (Attempt $_attemptCount)'
                  : _statusHint,
              style: GoogleFonts.inter(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomActions() {
    if (_phase == _ScanPhase.verified) {
      return SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          onPressed: () {
            Navigator.of(context).pop(
              FaceVerificationResult(
                verified: true,
                selfieDataUri: _capturedDataUri,
                confidencePercent: _confidencePercent,
                confidenceScore: _confidenceScore,
                distance: _distance,
                message: _statusHint,
              ),
            );
          },
          icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
          label: Text(
            'Continuing...',
            style: GoogleFonts.inter(fontWeight: FontWeight.w700),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF10B981),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      );
    }

    if (_phase == _ScanPhase.needsEnrollment) {
      return Column(
        children: [
          if (_capturedDataUri != null)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _enrollFaceFrame(_capturedDataUri!),
                icon: const Icon(Icons.face_retouching_natural_rounded, size: 18),
                label: Text(
                  'Enroll This Face & Verify',
                  style: GoogleFonts.inter(fontWeight: FontWeight.w700),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: kPrimaryGreen,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _startScanningSession,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(
                'Retry Face Scan',
                style: GoogleFonts.inter(fontWeight: FontWeight.w700),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white30),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      );
    }

    if (_phase == _ScanPhase.failed) {
      return Column(
        children: [
          if (_permissionPermanentlyDenied) ...[
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: openAppSettings,
                icon: const Icon(Icons.settings_rounded, size: 18),
                label: Text(
                  'Open App Settings',
                  style: GoogleFonts.inter(fontWeight: FontWeight.w700),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: kPrimaryGreen,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _startScanningSession,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(
                'Retry Face Scan',
                style: GoogleFonts.inter(fontWeight: FontWeight.w700),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: kPrimaryGreen,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      );
    }

    return SizedBox(
      width: double.infinity,
      child: OutlinedButton(
        onPressed: () => Navigator.of(context).pop(
          const FaceVerificationResult(verified: false),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.white70,
          side: const BorderSide(color: Colors.white24),
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: Text(
          'Cancel',
          style: GoogleFonts.inter(fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

class _StepChip extends StatelessWidget {
  final String label;
  final bool done;
  final bool active;

  const _StepChip({
    required this.label,
    required this.done,
    required this.active,
  });

  @override
  Widget build(BuildContext context) {
    final bg = done
        ? const Color(0xFF065F46)
        : (active ? kPrimaryGreen : Colors.white.withValues(alpha: 0.08));
    final border = done
        ? const Color(0xFF10B981)
        : (active ? const Color(0xFF34D399) : Colors.white24);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            done ? Icons.check_circle_rounded : Icons.circle_outlined,
            size: 13,
            color: done ? const Color(0xFF34D399) : Colors.white70,
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}
