using MathML, EzXML, Test

fn = "data/vinnakota_kemp_kushmeric_2006_exp45.cellml"
doc = readxml(fn)
docroot = doc.root
maths = extract_mathml(fn)
@test length(maths) == 24

@testset "public XML input interface" begin
    @test length(extract_mathml(doc)) == length(maths)
    @test length(extract_mathml(docroot)) == length(maths)

    xml = xml"<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><ci>x</ci><ci>y</ci></math>"
    @test string.(mathml_to_nums(xml)) == ["x", "y"]
    @test xml.name == "math"

    empty_xml = xml"<math xmlns=\"http://www.w3.org/1998/Math/MathML\"/>"
    empty_nums = mathml_to_nums(empty_xml)
    @test isempty(empty_nums)
    @test eltype(empty_nums) == MathML.Num
end

@testset "heaviside_or" begin
    @test MathML.heaviside_or([0.0]) == 0.0
    @test MathML.heaviside_or([1.0]) == 1.0
    @test MathML.heaviside_or([0.0, 0.0, 1.0, 0.0]) == 1.0
    @test MathML.heaviside_or(zeros(20)) == 0.0
    @test MathML.heaviside_or([zeros(19); 1.0]) == 1.0
    @test MathML.parse_str("<apply><or/><cn>0</cn><cn>1</cn><cn>0</cn></apply>") == 1.0
end
