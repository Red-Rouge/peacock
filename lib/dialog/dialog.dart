import 'package:flutter/material.dart';
export 'package:peacock/dialog/dialog_BlueTooth.dart';
export 'package:peacock/dialog/dialog_Member.dart';
export 'package:peacock/dialog/dialog_Team.dart';
export 'package:peacock/dialog/dialog_TeamCustom.dart';

void showMyDialog(BuildContext context, Widget dialog) {
  showDialog<void>(
    context: context,
    builder: (BuildContext context) {
      return dialog;
    },
  );
}
