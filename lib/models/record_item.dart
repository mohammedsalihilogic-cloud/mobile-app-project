part of '../main.dart';

class RecordItem {
  final int id;
  final String text;
  RecordItem(this.id, this.text);
  factory RecordItem.fromJson(Map<String, dynamic> j) =>
      RecordItem(j['id'] as int, _s(j['text']));
}
