# Serializable snapshots retain their generated serializers through plugin rules.
-keepattributes Signature,InnerClasses,EnclosingMethod

# L10n.label uses these enum class simple names as keys in EnumLabels.source.
# Preserve only their names; other app classes and generated serializers still optimize.
-keepnames enum com.ziweiliu.xiaojiudan.core.Glassware
-keepnames enum com.ziweiliu.xiaojiudan.core.Method
-keepnames enum com.ziweiliu.xiaojiudan.core.Ice
-keepnames enum com.ziweiliu.xiaojiudan.core.Garnish
-keepnames enum com.ziweiliu.xiaojiudan.core.Flavor
-keepnames enum com.ziweiliu.xiaojiudan.core.Occasion
