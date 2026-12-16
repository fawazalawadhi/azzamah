import 'package:supabase_flutter/supabase_flutter.dart';
import 'public_endpoints.dart';

/// إعدادات الاتصال بمشروع Supabase الخاص بمنصة عزامة.
///
/// !! مهم: استبدل القيمتين التاليتين بالقيم الحقيقية من مشروعك:
/// Supabase Dashboard -> Project Settings -> API
/// - url: قيمة "Project URL"
/// - anonKey: قيمة "anon public" من API Keys
class SupabaseConfig {
  static const String url = PublicEndpoints.supabaseUrl;
  static const String anonKey = PublicEndpoints.supabaseAnonKey;

  /// يُستدعى مرة وحدة عند إقلاع التطبيق (من main.dart)
  static Future<void> initialize() async {
    await Supabase.initialize(url: url, anonKey: anonKey);
  }
}

/// اختصار سريع للوصول لعميل Supabase من أي مكان بالتطبيق
/// (بعد استدعاء SupabaseConfig.initialize() في main.dart)
SupabaseClient get supabase => Supabase.instance.client;
