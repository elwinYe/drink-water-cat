import 'package:rive/src/runtime_artboard.dart';import 'package:flutter_test/flutter_test.dart';
import 'package:rive/src/rive_core/bones/root_bone.dart';
import 'package:rive/src/rive_core/bones/bone.dart';
class RigContext implements RuntimeArtboard { @override dynamic noSuchMethod(Invocation i){if(i.memberName==#markDependenciesDirty)return false;return super.noSuchMethod(i);} } void main(){test("bones",(){
final board=RigContext();final hip=RootBone()..context=board..id=1..x=3..y=4..length=30..rotation=.3;
final head=Bone()..context=board..id=2..parent=hip..length=5;
head.calculateWorldTransform();
print(head.tipWorldTranslation);
});}


