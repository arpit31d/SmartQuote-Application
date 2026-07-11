import 'dart:io';

void main() {
  final file = File('lib/main.dart');
  String content = file.readAsStringSync();
  content = content.replaceAll(r'\$u', r'$u');
  content = content.replaceAll(r'\$p', r'$p');
  content = content.replaceAll(r'\$r', r'$r');
  content = content.replaceAll(r'\$empEsc', r'$empEsc');
  content = content.replaceAll(r'\$typeEsc', r'$typeEsc');
  content = content.replaceAll(r'\$contentEsc', r'$contentEsc');
  content = content.replaceAll(r'\$timeStr', r'$timeStr');
  content = content.replaceAll(r'\$t', r'$t');
  content = content.replaceAll(r'\$e', r'$e');
  content = content.replaceAll(r'\$msgEsc', r'$msgEsc');
  content = content.replaceAll(r'\$promptEsc', r'$promptEsc');
  file.writeAsStringSync(content);
  print('Fixed!');
}
