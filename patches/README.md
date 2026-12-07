# patches/

在此目录放置需要在编译前覆盖到上游源码的文件。

目录结构必须与上游源码树一致，例如：

```
patches/target/linux/rtl9617c/patches-6.18/0999-my-fix.patch
```

构建脚本会把这里的文件复制到拉取下来的 `openwrt/` 对应路径后再开始编译。
不需要额外补丁时保持本目录为空即可。
