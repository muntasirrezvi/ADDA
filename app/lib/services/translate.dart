import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:google_mlkit_language_id/google_mlkit_language_id.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';

import '../ui/tokens.dart';
import '../widgets/common.dart' show toast;
import 'api.dart';

/// Auto translate (Adda Plus). It runs on the phone: no message is sent to any outside service.
/// The first time for a language the phone downloads that language once.
Future<String> translateText(String text) async {
  final id = LanguageIdentifier(confidenceThreshold: .4);
  String code;
  try {
    code = await id.identifyLanguage(text);
  } finally {
    await id.close();
  }
  final mine = PlatformDispatcher.instance.locale.languageCode;
  final from = BCP47Code.fromRawValue(code.split('-').first);
  final to = BCP47Code.fromRawValue(mine) ?? TranslateLanguage.english;
  if (from == null) throw Exception('This language cannot be translated yet');
  if (from == to) return text;
  final models = OnDeviceTranslatorModelManager();
  for (final l in [from, to]) {
    if (!await models.isModelDownloaded(l.bcpCode)) await models.downloadModel(l.bcpCode, isWifiRequired: false);
  }
  final t = OnDeviceTranslator(sourceLanguage: from, targetLanguage: to);
  try {
    return await t.translateText(text);
  } finally {
    await t.close();
  }
}

/// Shows the translation of [text] in a small sheet.
Future<void> showTranslation(BuildContext context, String text) async {
  if (!App.i.isPlus) return toast(context, 'Auto translate is for Adda Plus members', bad: true);
  final work = translateText(text);
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: const Color(0xFF150F1E),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (_) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: FutureBuilder<String>(
          future: work,
          builder: (_, s) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(text, maxLines: 4, overflow: TextOverflow.ellipsis, style: jost(12, FontWeight.w400, U.mute)),
            const SizedBox(height: 10),
            if (s.hasData)
              ConstrainedBox(constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .4), child: SingleChildScrollView(child: Text(s.data!, style: jost(16, FontWeight.w700))))
            else if (s.hasError)
              Text('Could not translate. Check your internet for the first download and try again.', style: jost(13, FontWeight.w600, U.gold))
            else
              Row(children: [const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)), const SizedBox(width: 10), Expanded(child: Text('Translating… the first time takes a little longer', style: jost(12, FontWeight.w400, U.mute)))]),
          ]),
        ),
      ),
    ),
  );
}
