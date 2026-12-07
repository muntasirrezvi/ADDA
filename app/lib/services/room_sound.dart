import 'package:flutter/foundation.dart';

/// "Room mute": this person hears nothing from the room (voices, music, gift and entrance sounds)
/// until they turn it back on. Only on this phone; everyone else hears the room as usual.
final roomSoundOff = ValueNotifier<bool>(false);
