# 按任务查询

[工具名与预览生成器](../../../tools/godot_debug.py) 只输出离线参数。按 [调试流程](SKILL.md) 激活。查询示例从仓库根执行。

```sh
python3 tools/godot_debug.py --list runtime
python3 tools/godot_debug.py --scene session --since 42 runtime_get_tree
python3 tools/godot_debug.py dbg_set_breakpoints dbg_stack_trace dbg_scopes dbg_variables
```
