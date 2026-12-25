// Geometry-only preview. Follow 3MF build items and production-extension references
// within the archive. Never follow external links or expand custom entities.
#import <Foundation/Foundation.h>
#include <libxml/xmlreader.h>
#include <simd/simd.h>
#include <vector>
#include <map>
#include <string>

namespace {
using namespace std;
using Key = pair<string,int>;
struct Instance { Key key; simd_float4x4 matrix; };
struct Object {
    vector<simd_float3> points;
    vector<uint32_t> indices;
    vector<Instance> children;
};
using Scene = map<Key,Object>;

bool parse(NSString *name, NSData *bytes, Scene &scene, vector<Instance> &build) {
    auto doc = xmlReaderForMemory((const char *)bytes.bytes,(int)bytes.length,nullptr,nullptr,
        XML_PARSE_NOERROR|XML_PARSE_NOWARNING|XML_PARSE_NONET|XML_PARSE_COMPACT);
    if (!doc) return false;
    unique_ptr<_xmlTextReader, decltype(&xmlFreeTextReader)> holder(doc,xmlFreeTextReader);
    Object *current = nullptr;
    string path = name.UTF8String;
    auto get = [&](const char *attr) {
        auto v = xmlTextReaderGetAttribute(doc,BAD_CAST attr);
        string s = v ? (const char *)v : "";
        xmlFree(v);
        return s;
    };
    auto integer = [&](const char *attr) { auto s = get(attr); return s.empty() ? -1 : (int)strtol(s.c_str(),0,10); };
    auto number = [&](const char *attr) { return strtof(get(attr).c_str(),0); };
    int status;
    while ((status=xmlTextReaderRead(doc))==1) {
        int type = xmlTextReaderNodeType(doc);
        if (type==XML_READER_TYPE_DOCUMENT_TYPE) return false;
        if (type!=XML_READER_TYPE_ELEMENT) continue;
        const char *tag = (const char *)xmlTextReaderConstLocalName(doc);
        if (!strcmp(tag,"object")) {
            if (scene.size()>50000) return false;
            current = &scene[{path,integer("id")}];
        } else if (current && !strcmp(tag,"vertex")) {
            current->points.push_back(simd_make_float3(number("x"),number("y"),number("z")));
        } else if (current && !strcmp(tag,"triangle")) {
            for (auto attr : {"v1","v2","v3"}) current->indices.push_back(integer(attr));
        } else if (!strcmp(tag,"component") || !strcmp(tag,"item")) {
            auto target = get("p:path");
            if (target.empty()) target = get("path");
            NSString *ref = [NSString stringWithUTF8String:target.c_str()].lowercaseString;
            if ([ref hasPrefix:@"/"]) ref = [ref substringFromIndex:1];
            if (!ref.length) ref = name;
            Instance inst{{ref.UTF8String,integer("objectid")},matrix_identity_float4x4};
            string transform = get("transform");
            if (!transform.empty()) {
                char *cursor = transform.data();
                for (int i=0; i<12; ++i) {
                    char *end;
                    inst.matrix.columns[i/3][i%3] = strtof(cursor,&end);
                    if (cursor==end) return false;
                    cursor=end;
                }
            }
            if (!strcmp(tag,"item")) build.push_back(inst);
            else if (current) current->children.push_back(inst);
        }
    }
    return status==0;
}
struct Output {
    vector<float> xyz;
    vector<uint32_t> triangles;
    int visited = 0;
    bool append(const Scene &scene,const Instance &inst,simd_float4x4 parent,int depth=0) {
        if (depth>32 || ++visited>50000) return false;
        auto found=scene.find(inst.key);
        if (found==scene.end()) return false;
        auto &obj=found->second;
        auto matrix=simd_mul(parent,inst.matrix);
        if (xyz.size()+3*obj.points.size()>6000000 || triangles.size()+obj.indices.size()>9000000) return false;
        uint32_t offset=(uint32_t)xyz.size()/3;
        for (auto p : obj.points) {
            auto q=simd_mul(matrix,simd_make_float4(p,1));
            for (int i=0;i<3;i++) {
                if (!isfinite(q[i]) || fabs(q[i])>1e9) return false;
                xyz.push_back(q[i]);
            }
        }
        for (auto i : obj.indices) {
            if (i>=obj.points.size()) return false;
            triangles.push_back(offset+i);
        }
        for (auto &child : obj.children) if (!append(scene,child,matrix,depth+1)) return false;
        return true;
    }
};
}
NSData *renderData(NSDictionary<NSString *, NSData *> *parts) {
    Scene scene;
    vector<Instance> build;
    for (NSString *name in parts) if (!parse(name,parts[name],scene,build)) return nil;
    Output out;
    for (auto &item : build) if (!out.append(scene,item,matrix_identity_float4x4)) return nil;
    if (out.triangles.empty()) return nil;
    uint32_t count=(uint32_t)out.xyz.size();
    NSMutableData *result=[NSMutableData dataWithBytes:&count length:4];
    [result appendBytes:out.xyz.data() length:4*count];
    [result appendBytes:out.triangles.data() length:4*out.triangles.size()];
    return result;
}
