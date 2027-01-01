#include "../Audio/MudAudio.h"
#include <assert.h>
#include <math.h>
#include <stdio.h>
static void eq(float got, float want) { assert(fabsf(got-want)<0.0001f); }
int main(void) {
    MudAudio *s=mud_create(256);
    assert(s);
    float inL[]={0.1f,0.2f,0.3f}, inR[]={0.4f,-0.1f,0.0f}, l[5],r[5];
    mud_configure(s,0,0,0,0,false,false,true);
    mud_push(s,inL,inR,3); mud_render(s,l,r,5);
    eq(l[0],0.4); eq(r[0],0.1); eq(l[1],-0.1); eq(r[1],0.2);
    eq(l[3],0); eq(r[4],0);
    mud_configure(s,0,0,0,0,true,false,true);
    mud_push(s,inL,inR,3); mud_render(s,l,r,3);
    eq(l[0],0.4); eq(r[0],0);
    mud_configure(s,0,0,0,0,false,true,true);
    mud_push(s,inL,inR,3); mud_render(s,l,r,3);
    eq(l[0],0); eq(r[0],0.1);
    mud_configure(s,6,0,0,0,false,false,false);
    mud_push(s,inL,NULL,3); mud_render(s,l,r,3);
    eq(l[0],0.1f*powf(10,6.0f/20)); eq(l[0],r[0]);
    eq(mud_peak(s,0),0.3); eq(mud_peak(s,1),0);
    mud_configure(s,0,0,-6,0,false,false,true);
    mud_push(s,inL,inR,3); mud_render(s,l,r,3);
    eq(l[0],0.4f*powf(10,-6.0f/20)); eq(r[0],0.1);
    mud_configure(s,12,12,12,12,false,false,true);
    mud_push(s,inL,inR,3); mud_render(s,l,r,3);
    eq(l[0],0.7); eq(r[0],0.7);
    float many[500]; for(int i=0;i<500;i++) many[i]=(float)i/1000;
    mud_configure(s,0,0,0,0,false,false,false);
    mud_push(s,many,NULL,500); mud_render(s,l,NULL,5);
    assert(mud_dropped(s)==244); eq(l[0],0.244f);
    // Wrap the ring repeatedly while reading matched blocks.
    mud_destroy(s); s=mud_create(256);
    for(int k=0;k<20000;k++) {
        mud_push(s,inL,inR,3); mud_render(s,l,r,3); eq(l[2],0.3f);
    }
    mud_destroy(s);
    puts("PASS: split, independent mute/gain, shared monitor, meter, limiter, underflow, backlog, ring wrap");
}
