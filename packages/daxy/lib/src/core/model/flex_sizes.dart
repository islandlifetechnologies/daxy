/// User-configurable `Flex`/`Row`/`Column` flex factors for the main GUI
/// layout, serialized to and from a map so the layout can be persisted.
///
/// The `column*Flex` values weight the columns of the request list header, while
/// the `row*Flex` values split the overall window into a content region and a
/// request-detail region.
class const FlexSizes({
  /// Flex weight of the "app"/plugin column in the request list header.
  final double columnAppFlex = 1.0,
  /// Flex weight of the duration column.
  final double columnDurationFlex = 1.0,
  /// Flex weight of the method column.
  final double columnMethodFlex = 1.0,
  /// Flex weight of the plugin column.
  final double columnPluginFlex = 1.0,
  /// Flex weight of the start-time column.
  final double columnStartFlex = 1.0,
  /// Flex weight of the status column.
  final double columnStatusFlex = 1.0,
  /// Flex weight of the URI column.
  final double columnUriFlex = 1.0,
  /// Flex weight of the content region in the main split row.
  final double rowContentFlex = 0.7,
  /// Flex weight of the request-detail region in the main split row.
  final double rowRequestFlex = 0.3,
}) {
  /// Rebuilds a [FlexSizes] from a persisted map, falling back to `null` (which
  /// yields the default flex) for any field that is absent.
  factory FlexSizes.fromJson(Map<String, dynamic> map) => FlexSizes(
        columnAppFlex: map['columnAppFlex'],
        columnDurationFlex: map['columnDurationFlex'],
        columnMethodFlex: map['columnMethodFlex'],
        columnPluginFlex: map['columnPluginFlex'],
        columnStartFlex: map['columnStartFlex'],
        columnStatusFlex: map['columnStatusFlex'],
        columnUriFlex: map['columnUriFlex'],
        rowContentFlex: map['rowContentFlex'],
        rowRequestFlex: map['rowRequestFlex'],
      );

  /// Returns a copy with any supplied flex factors replaced.
  FlexSizes copyWith({
    double? columnAppFlex,
    double? columnDurationFlex,
    double? columnMethodFlex,
    double? columnPluginFlex,
    double? columnStartFlex,
    double? columnStatusFlex,
    double? columnUriFlex,
    double? rowContentFlex,
    double? rowRequestFlex,
  }) =>
      FlexSizes(
        columnAppFlex: columnAppFlex ?? this.columnAppFlex,
        columnDurationFlex: columnDurationFlex ?? this.columnDurationFlex,
        columnMethodFlex: columnMethodFlex ?? this.columnMethodFlex,
        columnPluginFlex: columnPluginFlex ?? this.columnPluginFlex,
        columnStartFlex: columnStartFlex ?? this.columnStartFlex,
        columnStatusFlex: columnStatusFlex ?? this.columnStatusFlex,
        columnUriFlex: columnUriFlex ?? this.columnUriFlex,
        rowContentFlex: rowContentFlex ?? this.rowContentFlex,
        rowRequestFlex: rowRequestFlex ?? this.rowRequestFlex,
      );

  /// Serializes this layout configuration to a map for persistence.
  Map<String, dynamic> toJson() => {
        'columnAppFlex': columnAppFlex,
        'columnDurationFlex': columnDurationFlex,
        'columnMethodFlex': columnMethodFlex,
        'columnPluginFlex': columnPluginFlex,
        'columnStartFlex': columnStartFlex,
        'columnStatusFlex': columnStatusFlex,
        'columnUriFlex': columnUriFlex,
        'rowContentFlex': rowContentFlex,
        'rowRequestFlex': rowRequestFlex,
      };
}
