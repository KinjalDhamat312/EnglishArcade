import 'package:flutter/material.dart';

import '../../domain/dictation/text_check.dart';
import '../../theme.dart';

/// One sentence, with each word that was said directly above what was written for it.
/// Red words are wrong; yellow words were missed or added.
class SentenceCompare extends StatelessWidget {
  const SentenceCompare({required this.sentence, required this.pieces, required this.onTap, super.key});

  final String sentence;
  final List<Piece> pieces;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: Palette.line)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: pieces.any((p) => p.typed.isNotEmpty)
                ? Wrap(spacing: 7, runSpacing: 14, children: [for (final piece in pieces) _WordPair(piece)])
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(sentence, style: appText(17, color: Palette.amber)),
                      Text('You did not write this sentence.', style: appText(13, color: Palette.muted)),
                    ],
                  ),
          ),
          const SizedBox(width: 8),
          Icon(Icons.volume_up_outlined, color: Palette.muted, size: 20),
        ],
      ),
    ),
  );
}

class _WordPair extends StatelessWidget {
  const _WordPair(this.piece);

  final Piece piece;

  /// A blank keeps the line's height when there is no word.
  static String _join(List<Token> words) => words.isEmpty ? ' ' : words.map((t) => '${t.text}${t.marks}').join(' ');

  @override
  Widget build(BuildContext context) {
    final wrote = piece.isGap
        ? Palette.amber
        : piece.isCorrect
        ? Palette.muted
        : Palette.red;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(_join(piece.expected), style: appText(16, weight: 700, color: piece.isGap ? Palette.amber : Palette.text)),
        Text(
          _join(piece.typed),
          style: appText(
            16,
            color: wrote,
          ).copyWith(decoration: piece.expected.isEmpty ? TextDecoration.lineThrough : null, decorationColor: wrote),
        ),
      ],
    );
  }
}
