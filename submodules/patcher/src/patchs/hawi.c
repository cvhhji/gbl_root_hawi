#include "patchs/hawi.h"
#include "patchs/core.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "../../../hawi_ta/sha384.h"

static uint16_t r16(const unsigned char *p) { return p[0] | (uint16_t)p[1] << 8; }
static uint32_t r32(const unsigned char *p) { return p[0] | (uint32_t)p[1] << 8 | (uint32_t)p[2] << 16 | (uint32_t)p[3] << 24; }
static void w32(unsigned char *p, uint32_t v) { p[0]=v; p[1]=v>>8; p[2]=v>>16; p[3]=v>>24; }
static int within(uint32_t at, uint32_t bytes, uint32_t size) { return at <= size && bytes <= size-at; }

static int patch_known_profile(unsigned char *p,uint32_t size) {
    static const uint32_t edits[][3]={
        {0x68fc,0x3400046a,0x3400047f},{0x6aa4,0xb40000e0,0x14000007},
        {0x23474,0x3967551c,0x5280003c},{0x248e8,0x52800028,0x52800008},
        {0x24a10,0x3900c3fc,0x3900c3ff},{0x29e10,0x2a1603e0,0x52800000},
        {0x29e70,0x12000359,0x52800039},{0x2a804,0xd0000229,0x900001c9},
        {0x2a808,0x912bd529,0x910fc529}
    };
    const char *expected="3ed6306020f2fa0c712d06439866a3e6366b17b5186f679ad1adbbee04e9cb7cebf385beb4e6ad107c5ee88e78f9c4f1";
    if(size!=806912)return 0;
    unsigned char *normal=malloc(size),digest[48];char text[97];
    if(!normal)return -1;
    memcpy(normal,p,size);
    for(unsigned i=0;i<sizeof(edits)/sizeof(edits[0]);i++)memset(normal+edits[i][0],0,4);
    hawi_sha384(normal,size,digest);free(normal);
    for(unsigned i=0;i<48;i++)snprintf(text+i*2,3,"%02x",digest[i]);
    if(strcmp(text,expected))return 0;
    for(unsigned i=0;i<sizeof(edits)/sizeof(edits[0]);i++){
        uint32_t word=r32(p+edits[i][0]);
        if(word!=edits[i][1]&&word!=edits[i][2])return -1;
    }
    for(unsigned i=0;i<sizeof(edits)/sizeof(edits[0]);i++)w32(p+edits[i][0],edits[i][2]);
    puts("Hawi loader profile verified: stock, partial or patched input; nine edits complete");
    return 1;
}

static int find_pair(const unsigned char *p, uint32_t size, uint32_t *allow, uint32_t *result) {
    uint32_t matches=0;
    for (uint32_t at=0; within(at,4,size); at+=4) {
        uint32_t ins=r32(p+at);
        if ((ins & 0xfffffc00u)!=0x12000000u) continue;
        uint32_t first=at>1024?at-1024:0, last=size-at>1028?at+1028:size;
        uint32_t markers=0, tails=0, tail=0;
        for (uint32_t j=first; within(j,32,last); j+=4) {
            if (r32(p+j)==0x52800028u && r32(p+j+4)==0x52800729u) markers++;
            uint32_t v=r32(p+j);
            if (v!=0x52800000u && (v & 0xffe0ffffu)!=0x2a0003e0u) continue;
            if ((r32(p+j+4)&0xffc003ffu)!=0x910003ffu ||
                (r32(p+j+8)&0xfc000000u)!=0x94000000u ||
                (r32(p+j+12)&0xffc07fffu)!=0xa8c07bfdu) continue;
            for (uint32_t k=16;k<=24;k+=4) {
                if (r32(p+j+k)==0xd50323bfu && r32(p+j+k+4)==0xd65f03c0u) {
                    tail=j; tails++; break;
                }
            }
        }
        if (markers && tails==1) { *allow=at; *result=tail; matches++; }
    }
    return matches==1;
}

bool PatchHawiBuffer(char *data, int32_t signed_size) {
    if (signed_size<256) return false;
    uint32_t size=(uint32_t)signed_size;
    unsigned char *p=(unsigned char *)data;
    uint32_t pe=r32(p+60);
    if (memcmp(p,"MZ",2) || !within(pe,24,size) || memcmp(p+pe,"PE\0\0",4) || r16(p+pe+4)!=0xaa64) return false;
    uint32_t optional=pe+24, optbytes=r16(p+pe+20), count=r16(p+pe+6);
    if (optbytes<112 || !within(optional,optbytes,size) || r16(p+optional)!=0x20b || r16(p+optional+68)!=10 ||
        count==0 || count>96 || !within(optional+optbytes,count*40,size)) return false;
    uint32_t text=0,textbytes=0;
    for (uint32_t i=0;i<count;i++) {
        const unsigned char *s=p+optional+optbytes+i*40;
        uint32_t bytes=r32(s+16), raw=r32(s+20), va=r32(s+12);
        if (!within(raw,bytes,size) || (bytes && raw!=va)) return false;
        if (r32(s+36)&0x20000000u) {
            if (textbytes || (raw&3) || (bytes&3)) return false;
            text=raw; textbytes=bytes;
        }
    }
    static const unsigned char layout[]={'a',0,'n',0,'d',0,'r',0,'o',0,'i',0,'d',0,'_',0,'e',0,'s',0,'p',0,'_',0,'x',0,0,0};
    unsigned layouts=0;
    for (uint32_t i=0;within(i,sizeof(layout),size);i++) if (!memcmp(p+i,layout,sizeof(layout))) layouts++;
    if(!textbytes||layouts!=1)return false;
    int known=patch_known_profile(p,size);
    if(known)return known>0;
    uint32_t allow=0,result=0;
    if (!textbytes || layouts!=1 || !find_pair(p+text,textbytes,&allow,&result)) {
        puts("Unsupported or ambiguous Hawi loader profile"); return false;
    }
    unsigned char *original=malloc(size);
    if (!original) return false;
    memcpy(original,p,size);
    bool ok=PatchBuffer(data,signed_size);
    if (ok) {
        uint32_t ins=r32(p+text+allow);
        w32(p+text+allow,0x52800020u|(ins&31));
        w32(p+text+result,0x52800000u);
        for (uint32_t i=0;i<size;i++) {
            if (p[i]!=original[i] && (i<text || i-text>=textbytes)) { ok=false; break; }
        }
        printf("Hawi profile: allow=0x%X result=0x%X\n",text+allow,text+result);
    }
    if (!ok) memcpy(p,original,size);
    free(original);
    return ok;
}
