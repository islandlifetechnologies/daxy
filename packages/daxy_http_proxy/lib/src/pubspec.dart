import 'package:embed_annotation/embed_annotation.dart';
import 'package:ilt_lints_annotation/ilt_lints_annotation.dart';

part 'pubspec.g.dart';

@IgnoreExport()
@EmbedLiteral('../../pubspec.yaml')
const kPubspec = _$kPubspec;
