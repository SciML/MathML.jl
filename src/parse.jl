"""
    parse_node(node)

Parse one supported MathML XML element into its Symbolics representation.

# Arguments

- `node`: An XML element whose tag is one of the MathML tags implemented by MathML.jl,
  including `apply`, `cn`, `ci`, `piecewise`, `math`, and `lambda`.

# Returns

A scalar symbolic value, symbolic expression, callable generated from `<lambda>`, or
vector, depending on the MathML tag.

# Errors

Throws a `KeyError` for unsupported element names.

# Examples

```jldoctest
julia> parse_node(xml\"<apply><plus/><cn>2</cn><cn>3</cn></apply>\")
5.0
```
"""
function parse_node(node)
    name = nodename(node)
    if name == "apply"
        return parse_apply(node)
    elseif name == "ci"
        return parse_ci(node)
    elseif name == "cn"
        return parse_cn(node)
    elseif name == "math" || name == "vector"
        return [parse_node(e) for e in eachelement(node)]
    elseif name == "bvar"
        return parse_bvar(node)
    elseif name == "degree"
        return parse_node(firstelement(node))
    elseif name == "piecewise"
        return parse_piecewise(node)
    elseif name == "pi"
        return π
    elseif name == "exponentiale"
        return ℯ
    elseif name == "notanumber"
        return NaN
    elseif name == "infinity"
        return Inf
    elseif name == "true"
        return true
    elseif name == "false"
        return false
    else
        return tagmap[name](node)
    end
end

"""
    parse_str(str::AbstractString)

Parse a MathML XML string into a Symbolics expression.

# Arguments

- `str`: A well-formed XML string whose root is a supported MathML element.

# Returns

The value returned by [`parse_node`](@ref) for the document root.

# Examples

```jldoctest
julia> parse_str("<apply><plus/><cn>2</cn><cn>3</cn></apply>")
5.0
```
"""
function parse_str(str::AbstractString)
    doc = parsexml(str)
    return parse_doc(doc)
end

function parse_doc(doc)
    node = doc.root
    return parse_node(node)
end

"""
    parse_file(filename)

Read a MathML XML file and parse the document root into a Symbolics expression.

# Arguments

- `filename`: Path to a readable XML file whose root is a supported MathML element.

# Returns

The value returned by [`parse_node`](@ref) for the document root.

# Examples

```jldoctest
julia> filename = tempname(); write(filename, "<apply><times/><cn>3</cn><cn>2</cn></apply>"); parse_file(filename)
6.0
```
"""
function parse_file(fn::AbstractString)
    node = readxml(fn).root
    return parse_node(node)
end

"""
    parse_cn(node)

Parse a MathML `<cn>` numeric-constant element.

# Arguments

- `node`: A `<cn>` element. Plain text is parsed as `Float64`; a `type` attribute with
  a `<sep/>` child supports `e-notation`, `rational`, `complex-cartesian`, and
  `complex-polar` constants.

# Returns

A numeric value represented by the element.

# Examples

```jldoctest
julia> parse_cn(xml\"<cn>2.5</cn>\")
2.5
```
"""
function parse_cn(node)
    return if haskey(node, "type") && haselement(node)
        parse_cn_w_sep(node)
    else
        # Float64(Meta.parse(node.content))
        parse(Float64, node.content) # convert to Float64 for CellML compatibility
    end
end

function _parse_cn_part(s::AbstractString)
    v = tryparse(Int, s)
    v !== nothing && return v
    v = tryparse(Float64, s)
    v !== nothing && return v
    return Meta.parse(s)
end

"""
    parse_cn_w_sep(node)

parse a <cn type=".."> node

where type ∈ ["e-notation", "rational", "complex-cartesian", "complex-polar"]
"""
function parse_cn_w_sep(node)
    t1 = nothing
    t2 = nothing
    count = 0
    for n in eachnode(node)
        if istext(n)
            count += 1
            if count == 1
                t1 = n
            elseif count == 2
                t2 = n
            end
        end
    end
    count != 2 && error("stop, collaborate, and listen!, problem with <cn>")
    x1 = _parse_cn_part(t1.content)
    x2 = _parse_cn_part(t2.content)
    t = node["type"]
    return if t == "e-notation"
        x1 * exp10(x2)
    elseif t == "rational"
        Rational(x1, x2)
    elseif t == "complex-cartesian"
        Complex(x1, x2)
    elseif t == "complex-polar"
        x1 * exp(x2 * im)
    else
        error("$t in parse_cn_w_sep, somethings wrong")
    end
end

"""
    parse_ci(node)

Parse a MathML `<ci>` identifier element as a Symbolics variable.

# Arguments

- `node`: A `<ci>` element whose text content is the identifier name. Surrounding
  whitespace is ignored.

# Returns

A `Symbolics.Num` variable.

# Examples

```jldoctest
julia> string(parse_ci(xml\"<ci> x </ci>\"))
\"x\"
```
"""
function parse_ci(node)
    # c = Symbol(Meta.parse(strip(node.content)))
    c = Symbol(string(strip(node.content)))
    return (@variables $c)[1]
end

########## Parse piecewise ###################################################

"""
    parse_piecewise(node)

Parse a MathML `<piecewise>` node into a nested symbolic conditional expression.

# Arguments

- `node`: A `<piecewise>` element containing zero or more `<piece>` children and an
  optional `<otherwise>` child. Each `<piece>` contains a value followed by its
  condition.

# Returns

A nested `ifelse` symbolic expression. When `<otherwise>` is absent, the fallback is
`0.0`.

# Examples

```jldoctest
julia> parse_piecewise(xml\"<piecewise><piece><cn>1</cn><apply><gt/><cn>2</cn><cn>0</cn></apply></piece><otherwise><cn>0</cn></otherwise></piecewise>\")
1.0
```
"""
function parse_piecewise(node)
    pieces = typeof(node)[]
    otherwise = 0.0
    has_other = false
    for e in eachelement(node)
        nm = nodename(e)
        if nm == "piece"
            push!(pieces, e)
        elseif nm == "otherwise" && !has_other
            otherwise = parse_node(firstelement(e))
            has_other = true
        end
    end
    res = otherwise
    for i in length(pieces):-1:1
        p = pieces[i]
        e1 = firstelement(p)
        e2 = nextelement(e1)
        res = ifelse(parse_node(e2) > 0.5, parse_node(e1), res)
    end
    return res
end

"""
    parse_apply(node)

Parse a MathML `<apply>` element into a Symbolics expression.

# Arguments

- `node`: An `<apply>` element whose first child identifies an operation supported by
  MathML.jl and whose remaining children are its operands.

# Returns

The result of applying the represented operation to recursively parsed operands.

# Errors

Throws an error when `node` is not an `<apply>` element or its operation is unsupported.

# Examples

```jldoctest
julia> parse_apply(xml\"<apply><times/><cn>3</cn><cn>4</cn></apply>\")
12.0
```
"""
function parse_apply(node)
    nodename(node) != "apply" &&
        error("calling parse_apply requires the name of the element to be `apply`")
    op_node = firstelement(node)
    op = nodename(op_node)
    if op == "piecewise"
        return parse_piecewise(op_node)
    elseif op == "eq"
        e1 = nextelement(op_node)
        e2 = nextelement(e1)
        return Symbolics.:~(parse_node(e1), parse_node(e2))
    elseif op == "times" || op == "and"
        e = nextelement(op_node)
        acc = parse_node(e)
        while hasnextelement(e)
            e = nextelement(e)
            acc = acc * parse_node(e)
        end
        return acc
    elseif op == "plus"
        e = nextelement(op_node)
        acc = parse_node(e)
        while hasnextelement(e)
            e = nextelement(e)
            acc = acc + parse_node(e)
        end
        return acc
    elseif op == "minus"
        e1 = nextelement(op_node)
        if !hasnextelement(e1)
            return -parse_node(e1)
        end
        return parse_node(e1) - parse_node(nextelement(e1))
    elseif op == "divide"
        e1 = nextelement(op_node)
        e2 = nextelement(e1)
        return parse_node(e1) / parse_node(e2)
    elseif op == "power"
        e1 = nextelement(op_node)
        e2 = nextelement(e1)
        return parse_node(e1)^parse_node(e2)
    elseif op == "ln"
        return log(parse_node(nextelement(op_node)))
    elseif op == "exp"
        return exp(parse_node(nextelement(op_node)))
    elseif op == "sin"
        return sin(parse_node(nextelement(op_node)))
    elseif op == "cos"
        return cos(parse_node(nextelement(op_node)))
    else
        f = applymap[op]
        elms = elements(node)
        cs = [parse_node(elms[i]) for i in 2:length(elms)]
        return f(cs)
    end
end

"""
    parse_bvar(node)

Parse a MathML `<bvar>` bound-variable element.

# Arguments

- `node`: A `<bvar>` element containing an identifier and, optionally, a `<degree>`.

# Returns

A tuple `(variable, degree)`. The degree defaults to `1`.

# Examples

```jldoctest
julia> parse_bvar(xml\"<bvar><ci>x</ci><degree><cn>2</cn></degree></bvar>\")
(x, 2.0)
```
"""
function parse_bvar(node)
    e1 = firstelement(node)
    if !hasnextelement(e1)
        return (parse_node(e1), 1)
    end
    e2 = nextelement(e1)
    if !hasnextelement(e2)
        return (parse_node(e1), parse_node(e2))
    end
    return Tuple(parse_node(e) for e in eachelement(node))
end

"""
    parse_diff(x)

parse a <diff>

"""
function parse_diff(a)
    (iv, deg), x = a
    deg = trunc(Int, deg)
    # num = Num(Symbolics.Sym{Symbolics.FnType{Tuple{Real},Real}}(Symbol(x))(iv))
    D = Differential(iv)^deg
    return D(x)
end

"""
    parse_lambda(node)

Parse a MathML `<lambda>` element as a Julia callable.

# Arguments

- `node`: A `<lambda>` element with one or more `<bvar>` children followed by an
  `<apply>` body.

# Returns

A generated function that evaluates the parsed symbolic body for the declared bound
variables.

# Examples

```jldoctest
julia> f = parse_lambda(xml\"<lambda><bvar><ci>x</ci></bvar><apply><plus/><ci>x</ci><cn>1</cn></apply></lambda>\"); f(2)
1-element Vector{Float64}:
 3.0
```

```xml
<lambda>
  <bvar> x1 </bvar><bvar> xn </bvar>
   expression-in-x1-xn
</lambda>
```
"""
function parse_lambda(node)
    es = elements(node)
    vars = findall("//x:bvar | //bvar", node, ["x" => MathML.mathml_ns])
    # vars2 = findall("//bvar", node) # works in tests
    # vars = union(vars, vars2) # FIX

    args = first.(parse_bvar.(vars))
    num = parse_apply(es[end])
    return eval(build_function([num], args...)[1])
end
