import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:peacock/data/lovelive.dart';

void main() {
  test('目录规模与命名完整', () {
    expect(Team.teamCount, 7);
    expect(
      Team.allTeam.fold<int>(0, (sum, t) => sum + t.memberCount),
      greaterThanOrEqualTo(74),
    );

    for (final team in Team.allTeam) {
      expect(team.teamName, isNotEmpty);
      expect(team.url, isNotEmpty);
      expect(team.memberCount, greaterThan(0), reason: '${team.teamName} 没有成员');
      final names = team.allMembers.map((e) => e.name).toList();
      expect(
        names.toSet().length,
        names.length,
        reason: '${team.teamName} 有重名',
      );
      for (final m in team.allMembers) {
        expect(m.name, isNotEmpty);
        expect(m.avatarUrl, isNotEmpty);
      }
    }
  });

  test('小队人数合计等于团队人数', () {
    for (final team in Team.allTeam) {
      if (team.subTeams.isEmpty) continue;
      final subTotal = team.subTeams.fold<int>(
        0,
        (sum, g) => sum + g.memberCount,
      );
      expect(subTotal, team.memberCount, reason: '${team.teamName} 小队人数对不上');
    }
  });

  test('getTeam 越界回落到第一队', () {
    expect(Team.getTeam(0).teamName, Team.muse.teamName);
    expect(Team.getTeam(-1).teamName, Team.muse.teamName);
    expect(Team.getTeam(999).teamName, Team.muse.teamName);
  });

  test('成员可 JSON 往返（持久化用）', () {
    final original = Team.liella.getIndex(0);
    final back = Member.fromJson(original.toJson());
    expect(back, original);
  });

  test('所有头像/立绘/团队图标资源都存在', () {
    for (final team in Team.allTeam) {
      expect(File(team.url).existsSync(), isTrue, reason: '缺团队图标 ${team.url}');
      for (final m in team.allMembers) {
        expect(
          File(m.avatarUrl).existsSync(),
          isTrue,
          reason: '缺头像 ${m.avatarUrl}',
        );
        expect(
          File(m.styleUrl).existsSync(),
          isTrue,
          reason: '缺立绘 ${m.styleUrl}',
        );
      }
    }
    for (final url in subTeamIconUrlMap.values) {
      if (url.isEmpty) continue;
      expect(File(url).existsSync(), isTrue, reason: '缺小队图标 $url');
    }
  });
}
