import 'package:flutter/material.dart';

/// Names, colours and pictures of the five Room Rocket levels.
/// The launch videos are drawn by tools/rocket/render.py.

const rocketNames = ['SPARK', 'COMET', 'NEBULA', 'PHOENIX', 'TITAN'];
const rocketTint = [Color(0xFF2B7BFF), Color(0xFFFF5A2B), Color(0xFF8A3BFF), Color(0xFFFFAE1F), Color(0xFFE9C46A)];

/// card picture of a level
String rocketCard(int level) => 'assets/rocket/card${level.clamp(1, 5)}.webp';

/// launch video of a level
String rocketVideo(int level) => 'assets/rocket/launch${level.clamp(1, 5)}.mp4';
