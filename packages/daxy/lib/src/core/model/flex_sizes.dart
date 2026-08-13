class FlexSizes {
  FlexSizes({
    this.columnAppFlex = 1.0,
    this.columnDurationFlex = 1.0,
    this.columnMethodFlex = 1.0,
    this.columnPluginFlex = 1.0,
    this.columnStartFlex = 1.0,
    this.columnStatusFlex = 1.0,
    this.columnUriFlex = 1.0,
    this.rowContentFlex = 0.7,
    this.rowRequestFlex = 0.3,
  });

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

  final double columnAppFlex;
  final double columnDurationFlex;
  final double columnMethodFlex;
  final double columnPluginFlex;
  final double columnStartFlex;
  final double columnStatusFlex;
  final double columnUriFlex;
  final double rowContentFlex;
  final double rowRequestFlex;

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
