import 'package:flutter_test/flutter_test.dart';
import 'package:xchangehub/services/supabase_profile.dart';
import 'package:xchangehub/models/user_model.dart';

void main(){
final user=UserModel(uid:'owner',email:'owner@example.invalid',fullName:'Old',username:'student',createdAt:DateTime.utc(2026),lastActive:DateTime.utc(2026),xpPoints:777);
test('profile merge preserves Firebase identity and progress',(){
final result=SupabaseProfile.merge(user,{'uid':'owner','profile':{...SupabaseProfile.fields(user),'display_name':'Updated','learns':['SQL'],'xpPoints':9999}});
expect(result.fullName,'Updated');
expect(result.skillsToLearn,['SQL']);
expect(result.xpPoints,777);
expect(result.email,user.email);
expect(SupabaseProfile.fields(result).keys,unorderedEquals(['display_name','bio','avatar_path','teaches','learns']));
});
test('rejects another account',(){
expect(()=>SupabaseProfile.merge(user,{'uid':'someone else'}),throwsFormatException);
});
}
