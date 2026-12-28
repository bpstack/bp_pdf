import 'package:flutter/foundation.dart';

/// Phones and tablets: touch input, and sharing instead of saving to a path.
bool get isMobilePlatform =>
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.iOS;
