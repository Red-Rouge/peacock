import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peacock/controller/person/person_controller.dart';
import 'package:peacock/data/person.dart';
import 'package:shared_preferences/shared_preferences.dart';

Member member(int index, String name) => Member(
      index: index,
      name: name,
      color: const Color(0xFF112233),
      subTeam: SubTeam.none,
    );

PersonController newController(String key) => PersonController(
      storeKey: key,
      draftDebounce: Duration.zero,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  test('保存 → 改名 → 读取 → 删除', () async {
    final c = newController('t_basic');
    await c.load();
    c.addMembers([member(0, 'A'), member(1, 'B')]);

    await c.saveList('一队');
    expect(c.savedNames, <String>['一队']);

    await c.renameList('一队', '新队');
    expect(c.savedNames, <String>['新队']);

    c.clearMembers();
    await c.loadList('新队');
    expect(c.members.map((e) => e.name).toList(), <String>['A', 'B']);

    final preview = await c.peekList('新队');
    expect(preview.length, 2);

    await c.deleteList('新队');
    expect(c.savedNames, isEmpty);
  });

  test('重名 / 空名 / 不存在 都抛带错误码的异常', () async {
    final c = newController('t_errors');
    await c.load();
    c.addMember(member(0, 'A'));

    expect(
      () => c.saveList('  '),
      throwsA(isA<PersonException>()
          .having((e) => e.code, 'code', PersonError.emptyName)),
    );

    await c.saveList('队');
    await expectLater(
      c.saveList('队'),
      throwsA(isA<PersonException>()
          .having((e) => e.code, 'code', PersonError.duplicateName)),
    );

    await expectLater(
      c.loadList('不存在'),
      throwsA(isA<PersonException>()
          .having((e) => e.code, 'code', PersonError.notFound)),
    );

    await expectLater(
      c.deleteList('不存在'),
      throwsA(isA<PersonException>()
          .having((e) => e.code, 'code', PersonError.notFound)),
    );
  });

  test('空队伍不能保存、覆盖保存可以更新', () async {
    final c = newController('t_overwrite');
    await c.load();

    await expectLater(
      c.saveList('空队'),
      throwsA(isA<PersonException>()
          .having((e) => e.code, 'code', PersonError.emptyMembers)),
    );

    c.addMember(member(0, 'A'));
    await c.saveList('队');
    c.addMember(member(1, 'B'));
    await c.saveList('队', overwrite: true);

    final preview = await c.peekList('队');
    expect(preview.length, 2);
    expect(c.savedNames.length, 1);
  });

  test('草稿：进程被杀后能恢复上次编辑', () async {
    final a = newController('t_draft');
    await a.load();
    a.addMember(member(0, 'A'));
    a.addMember(member(1, 'B'));
    await a.flushDraft();

    // 模拟重启：新建控制器读同一份存储
    final b = newController('t_draft');
    await b.load();
    expect(b.members.map((e) => e.name).toList(), <String>['A', 'B']);
    expect(b.curIndex.value, 0);
  });

  test('脏数据 / 版本不符不炸', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      't_bad': '{"v":1,"data":{"current":"oops","lists":"bad"}}',
      't_old': '{"v":99,"data":{"current":[{"index":1,"name":"A"}]}}',
      't_broken': 'not a json',
    });

    final bad = newController('t_bad');
    await bad.load();
    expect(bad.members, isEmpty);
    expect(bad.savedNames, isEmpty);

    final old = newController('t_old');
    await old.load();
    expect(old.members, isEmpty, reason: '版本不符按空文档处理');

    final broken = newController('t_broken');
    await broken.load();
    expect(broken.members, isEmpty);
  });

  test('成员上限与重复加入', () async {
    final c = newController('t_limit');
    await c.load();
    c.addMembers(List<Member>.generate(16, (i) => member(i, 'M$i')));
    expect(c.isFull, isTrue);

    expect(
      () => c.addMember(member(99, 'X')),
      throwsA(isA<PersonException>()
          .having((e) => e.code, 'code', PersonError.listFull)),
    );
    expect(
      () => c.addMember(member(0, 'M0')),
      throwsA(isA<PersonException>()
          .having((e) => e.code, 'code', PersonError.memberExists)),
    );

    // 批量加入：满了/重复的静默跳过，返回实际加入数
    expect(c.addMembers([member(100, 'Y')]), 0);
  });

  test('排序与游标', () async {
    final c = newController('t_order');
    await c.load();
    c.addMembers([member(0, 'A'), member(1, 'B'), member(2, 'C')]);

    c.moveMember(2, 0);
    expect(c.members.map((e) => e.name).toList(), <String>['C', 'A', 'B']);

    expect(c.isFirst, isTrue);
    c.next();
    expect(c.curIndex.value, 1);
    c.jumpTo(99);
    expect(c.curIndex.value, 2);
    expect(c.isLast, isTrue);
  });
}
