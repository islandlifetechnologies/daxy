import 'dart:convert';

import 'package:daxy_common/daxy_common.dart';
import 'package:logging/logging.dart';
import 'package:template_expressions/template_expressions.dart';

final _logger = Logger('InterceptorCondition');

extension InterceptorConditionExtension on InterceptorCondition {
  bool matches(InterceptorContext ctx) {
    final context = ctx.asContext();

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
          final evaluated = template.evaluate(
            context: {...context, 'value': value},
          );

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
