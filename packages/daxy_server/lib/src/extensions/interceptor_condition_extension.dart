import 'dart:convert';

import 'package:daxy_common/daxy_common.dart';
import 'package:logging/logging.dart';
import 'package:template_expressions/template_expressions.dart';

final _logger = Logger('InterceptorCondition');

/// Server-side matching logic for an [InterceptorCondition].
///
/// A condition resolves a value out of the [InterceptorContext] via its
/// [InterceptorCondition.contextPath] and compares it against its
/// [InterceptorCondition.criteria].
extension InterceptorConditionExtension on InterceptorCondition {
  /// Returns whether this condition matches [ctx].
  ///
  /// The [contextPath] is auto-wrapped as a template (`${...}`) when it is not
  /// already one, then evaluated to a value. When [criteria] begins with `${` it
  /// is itself a template expression evaluated with the resolved value exposed as
  /// `value`; otherwise it is a [RegExp] the resolved value must match.
  bool matches(InterceptorContext ctx) {
    final context = ctx.asContext();

    // Auto-wrap a bare path so it is treated as a template expression.
    var input = contextPath;
    if (!input.startsWith(r'${')) {
      input = '\${$input}';
    }
    dynamic value = Template(input).evaluate(context: context);
    var result = false;
    if (value != null) {
      try {
        if (criteria.startsWith(r'${')) {
          final template = Template(criteria);

          try {
            // Try to see if the value is a JSON encoded string.  If so, pass
            // the decoded value to the template rather than the encoded string
            // value.
            value = json.decode(value);
          } catch (_) {
            // no-op; not JSON
          }
          // Expose the resolved value to the criteria template as `value`.
          final evaluated = template.evaluate(
            context: {...context, 'value': value},
          );

          // Accept either a boolean true or the string "true".
          result =
              evaluated == true ||
              evaluated?.toString().toLowerCase() == 'true';
        } else {
          final regEx = RegExp(criteria);
          result = regEx.hasMatch(value);
        }
      } catch (e, stack) {
        _logger.severe(
          'Error evaluating [$criteria] against [$value].',
          e,
          stack,
        );
      }
    }
    return result;
  }
}
