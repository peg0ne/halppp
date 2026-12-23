struct MapOperator
    string obj_name = EMPTY
    string expression = EMPTY
    Token operator_type = Token()
    Option<string> iterator_name = None<string>()
    MapOperator => do return
    fn to_ha int order, string operate_on => string
        let map_op_str = $"> {get_lambda_name(order)} = ()\n"
        if order == 0
            map_op_str += $"let {obj_name} = {operate_on}\n"
            switch operator_type
                case Token::Where dobr map_op_str += where_to_ha()
                case Token::Select dobr map_op_str += $"return Some({expression})\n"
            ;
            return map_op_str + "\n;\n"
        ;
        // The item is None when an earlier where dropped it, the expression must not run then
        let opt = $"{obj_name}_as_opt"
        map_op_str += $"let {opt} = {operate_on}()\n"
        switch operator_type
            case Token::Where
                map_op_str += $"if {opt}.is_none() do return {opt}\n"
                map_op_str += $"let {obj_name} = {opt}.value_unsafe()\n"
                map_op_str += where_to_ha()
                break
            case Token::Select
                // decltype gives the type of the result without running the expression
                let select_fn = $"{obj_name}_select"
                let call = $"{select_fn}({opt}.value_unsafe())"
                map_op_str += $"> {select_fn} = (auto {obj_name}) doremi Some({expression})\n"
                map_op_str += $"if {opt}.is_none() do return decltype({call})()\n"
                map_op_str += $"return {call}\n"
                break
        ;
        return map_op_str + "\n;\n"
    ;
    fn where_to_ha => string doremi $"return {expression} ? Some({obj_name}) : None({obj_name})\n"
    fn get_lambda_name int order => string
        let lambda_name = $"{obj_name}_lambda_z"
        for i until order do lambda_name += "z"
        return lambda_name
    ;
;

struct Map
    string assigning_value = EMPTY
    string operator_on_value = EMPTY
    string type_to_output = EMPTY
    vector<MapOperator> operations = {}
    Map => do return
    fn to_ha => string
        let iterator_obj = $"{assigning_value}_out_map_value_xzxzxzxzxzx"
        let selected_obj = $"map_{iterator_obj}_out_sdfgsg"
        let map_str = $"{iterator_obj} in {operator_on_value}\n"
        foreach i, operation in operations
            map_str += i == 0 ? operation.to_ha(i, iterator_obj) : operation.to_ha(i, operations[i - 1].get_lambda_name(i - 1))
            if i == operations.size() - 1
                map_str += $"\nselect {selected_obj} from {operation.get_lambda_name(i)}()\n"
                map_str += $"\n{assigning_value}.push_back({selected_obj})\n;\n;\n"
            ;
        ;
        return map_str        
    ;
    fn to_cpp => string
        let compiler_t = temp_compiler(to_ha())
        let map_str = $"vector<{type_to_output}> {assigning_value};\n"
        map_str += for_construct(&compiler_t, true).to_cpp(0)
        return map_str
    ;
;
