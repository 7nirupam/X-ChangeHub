import 'package:flutter_test/flutter_test.dart';
import 'package:xchangehub/services/session_checkout.dart';
import 'package:xchangehub/services/growth.dart';

void main(){
 test('sandbox claims cannot enable a paid order in a public build',()async{
  final h=Growth(false);
  h.data={'testCheckout':true,'adminSandbox':true};
  expect(SessionCheckout.canCharge(h.data,plan:true),testRelease);
  expect(SessionCheckout.canCharge(h.data,plan:false),isFalse);
  expect(await SessionCheckout.start(h,{'id':'session'},100),SessionCheckout.describe('unavailable'));
  expect(SessionCheckout.canCharge({},plan:true),isFalse);
  h.dispose();
 });
}
