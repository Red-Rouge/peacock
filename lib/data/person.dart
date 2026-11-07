import 'package:flutter/material.dart';

/// 小队（沿用 ll_controller_2 的定义，方便直接复用那边的角色数据）
enum SubTeam {
  printemps,
  lilyWhite,
  bibi,
  cyaRon,
  azalea,
  guiltyKiss,
  azuna,
  qu4rtz,
  diverdiva,
  r3birth,
  catchu,
  kaleidosCore,
  syncri5e,
  ceriseBouquet,
  dollchestra,
  miraCraPark,
  edelNote,
  gms,
  none,
}

/// 人物（角色成员）。
///
/// 字段与 ll_controller_2 的 `Member` 保持一致，那边的静态数据可以直接拷进来用；
/// 但持久化改成 int 存色值、解析全部容错（缺字段/类型不对不抛异常）。
@immutable
class Member {
  const Member({
    required this.index,
    required this.name,
    required this.color,
    this.avatarUrl = '',
    this.styleUrl = '',
    this.subTeam = SubTeam.none,
  });

  factory Member.fromJson(Map<String, dynamic> json) {
    return Member(
      index: _asInt(json['index']) ?? 0,
      name: _asString(json['name']) ?? '',
      color: Color(_asInt(json['colorValue']) ?? 0xFF9E9E9E),
      avatarUrl: _asString(json['avatarUrl']) ?? '',
      styleUrl: _asString(json['styleUrl']) ?? '',
      subTeam: _asSubTeam(json['subTeam']),
    );
  }

  final int index;
  final String name;
  final Color color;
  final String avatarUrl;
  final String styleUrl;
  final SubTeam subTeam;

  Map<String, dynamic> toJson() => {
    'index': index,
    'name': name,
    'colorValue': color.toARGB32(),
    'avatarUrl': avatarUrl,
    'styleUrl': styleUrl,
    'subTeam': subTeam.name,
  };

  Member copyWith({
    int? index,
    String? name,
    Color? color,
    String? avatarUrl,
    String? styleUrl,
    SubTeam? subTeam,
  }) {
    return Member(
      index: index ?? this.index,
      name: name ?? this.name,
      color: color ?? this.color,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      styleUrl: styleUrl ?? this.styleUrl,
      subTeam: subTeam ?? this.subTeam,
    );
  }

  static int? _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }

  static String? _asString(Object? value) {
    if (value is String) return value;
    if (value == null) return null;
    return value.toString();
  }

  static SubTeam _asSubTeam(Object? value) {
    if (value is String) {
      for (final t in SubTeam.values) {
        if (t.name == value) return t;
      }
    }
    return SubTeam.none;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Member &&
          index == other.index &&
          name == other.name &&
          color == other.color &&
          avatarUrl == other.avatarUrl &&
          styleUrl == other.styleUrl &&
          subTeam == other.subTeam;

  @override
  int get hashCode =>
      Object.hash(index, name, color, avatarUrl, styleUrl, subTeam);

  @override
  String toString() => 'Member($index, $name, ${subTeam.name})';
}

/// 人物存储相关的错误
enum PersonError {
  emptyName,
  nameTooLong,
  duplicateName,
  notFound,
  listFull,
  memberExists,
  memberNotFound,
  emptyMembers,

  /// 落盘失败（磁盘满 / 系统拒绝），数据没有真正保存
  storageFailed,
}

class PersonException implements Exception {
  PersonException(this.code, this.message, {this.cause});

  final PersonError code;
  final String message;
  final Object? cause;

  /// 可直接展示给用户的文案
  String get friendly {
    switch (code) {
      case PersonError.emptyName:
        return '名称不能为空';
      case PersonError.nameTooLong:
        return '名称太长，请控制在 32 个字以内';
      case PersonError.duplicateName:
        return '已经有同名的队伍了';
      case PersonError.notFound:
        return '找不到这个队伍，可能已被删除';
      case PersonError.listFull:
        return '成员已达上限';
      case PersonError.memberExists:
        return '这个人已经在队伍里了';
      case PersonError.memberNotFound:
        return '队伍里没有这个人';
      case PersonError.emptyMembers:
        return '队伍里还没有人，先加成员再保存';
      case PersonError.storageFailed:
        return '保存失败：写入存储出错，请检查手机剩余空间后重试';
    }
  }

  @override
  String toString() => 'PersonException(${code.name}): $message';
}
