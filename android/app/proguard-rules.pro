# Retrofit interfaces and Kotlin serialization are retained by generated serializers.
-keepattributes Signature, InnerClasses, EnclosingMethod, *Annotation*

-keepclassmembers class com.lover.app.core.model.** {
    <fields>;
}
-keep class com.lover.app.core.model.**$$serializer { *; }
-keepclassmembers class com.lover.app.core.network.** {
    <methods>;
}

-keep class cn.jpush.** { *; }
-keep class cn.jiguang.** { *; }
-dontwarn cn.jpush.**
-dontwarn cn.jiguang.**
-keep class com.xiaomi.push.** { *; }
-keep class com.xiaomi.mipush.** { *; }
-dontwarn com.xiaomi.push.**
-dontwarn com.xiaomi.mipush.**

# 阿里云号码认证 SDK（授权页依赖 AppCompat）
-keep class androidx.appcompat.app.AppCompatActivity
-keep class androidx.core.content.ContextCompat { *; }
-keep class com.mobile.auth.** { *; }
-dontwarn com.mobile.auth.**
