/// A DECISION TREE.
///
/// DSA: a BINARY TREE where every inner node (a BRANCH) asks a yes/no
/// question and has exactly two children, and every end node (a LEAF)
/// holds an answer. To decide, you WALK from the root down to a leaf:
/// answer the question, go to the yes-child or the no-child, repeat.
///
/// Complexity: one decision costs O(depth), because we visit one node per
/// level. A tree of depth 4 means at most 4 questions, so it is
/// effectively O(1). Compare that with the odds engine (thousands of
/// simulated hands): the TREE is the cheap part of a bot's turn.
///
/// The tree is generic: [S] is what the questions look at (the
/// situation) and [A] is what a leaf produces (the action).
abstract class DecisionNode<S, A> {
  const DecisionNode();

  /// Walk down to a leaf and return its answer. Every question answered
  /// and the final leaf are written to [path], so a screen can show WHY.
  A walk(S input, List<String> path);

  /// How many questions deep is the deepest leaf? (A leaf has height 0.)
  int get height;

  /// How many answers (leaves) does this tree have?
  int get leafCount;

  /// Print this tree, one node per line. [edge] is 'yes: ' or 'no: '.
  void writeTo(StringBuffer out, int depth, String edge);

  /// DSA: PRE-ORDER TRAVERSAL (node first, then yes-subtree, then
  /// no-subtree), written with recursion.
  String describe() {
    final out = StringBuffer();
    writeTo(out, 0, '');
    return out.toString();
  }
}

/// An inner node: a question with a yes-child and a no-child.
class DecisionBranch<S, A> extends DecisionNode<S, A> {
  final String question;
  final bool Function(S input) test;
  final DecisionNode<S, A> yes;
  final DecisionNode<S, A> no;

  const DecisionBranch(
    this.question,
    this.test, {
    required this.yes,
    required this.no,
  });

  @override
  A walk(S input, List<String> path) {
    final answer = test(input);
    path.add('$question ${answer ? 'yes' : 'no'}');
    return (answer ? yes : no).walk(input, path); // go down ONE side only
  }

  @override
  int get height => 1 + (yes.height > no.height ? yes.height : no.height);

  @override
  int get leafCount => yes.leafCount + no.leafCount;

  @override
  void writeTo(StringBuffer out, int depth, String edge) {
    out.writeln('${'  ' * depth}$edge? $question');
    yes.writeTo(out, depth + 1, 'yes: ');
    no.writeTo(out, depth + 1, 'no: ');
  }
}

/// An end node: the answer. [build] turns the situation into the final
/// action (for example, "how much exactly should I raise?").
class DecisionLeaf<S, A> extends DecisionNode<S, A> {
  final String label;
  final A Function(S input) build;

  const DecisionLeaf(this.label, this.build);

  @override
  A walk(S input, List<String> path) {
    path.add(label);
    return build(input);
  }

  @override
  int get height => 0;

  @override
  int get leafCount => 1;

  @override
  void writeTo(StringBuffer out, int depth, String edge) {
    out.writeln('${'  ' * depth}$edge-> $label');
  }
}