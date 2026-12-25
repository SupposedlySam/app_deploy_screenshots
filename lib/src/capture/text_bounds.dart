import 'package:flutter/rendering.dart';

/// Finds text drawn outside a rectangle.
abstract final class TextBounds {
  /// The text of every paragraph under [root] with a line that reaches
  /// outside [area], which is in [root]'s coordinates.
  ///
  /// Walks the tree as a screen reader would, so text that isn't shown
  /// (`Offstage`, zero opacity) doesn't count, nor do icons, nor anything in
  /// an `ExcludeSemantics`, which is how a slide marks text as decoration.
  static List<String> outside(RenderBox root, Rect area) {
    // Layout in points then scaled to pixels leaves rounding error; half a
    // point is not a mistake anyone can see.
    final allowed = area.inflate(0.5);
    final found = <String>[];
    void visit(RenderObject object) {
      if (object is RenderParagraph) {
        final text = object.text.toPlainText().trim();
        if (text.isNotEmpty && _reachesOutside(object, root, allowed)) {
          found.add(text);
        }
      }
      object.visitChildrenForSemantics(visit);
    }

    visit(root);
    return found;
  }

  /// Checks the lines rather than the paragraph's box: a short centred line
  /// in a wide box is only as wide as its words, and a long one can overflow
  /// the box it was given.
  static bool _reachesOutside(
    RenderParagraph paragraph,
    RenderBox root,
    Rect allowed,
  ) {
    final transform = paragraph.getTransformTo(root);
    final length = paragraph.text.toPlainText().length;
    return paragraph
        .getBoxesForSelection(
          TextSelection(baseOffset: 0, extentOffset: length),
        )
        .map((box) => MatrixUtils.transformRect(transform, box.toRect()))
        .any(
          (r) =>
              r.left < allowed.left ||
              r.top < allowed.top ||
              r.right > allowed.right ||
              r.bottom > allowed.bottom,
        );
  }
}
