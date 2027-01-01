#include "MudAudio.h"
#include <stdatomic.h>
#include <stdlib.h>
#include <math.h>
#define CAP 16384u
#define MASK (CAP-1u)
struct MudAudio {
    float frame[CAP][2];
    _Atomic uint32_t read, write, dropped;
    _Atomic float peak_l, peak_r;
    _Atomic float mic_l, mic_r, out_l, out_r;
    _Atomic bool mute_l, mute_r, split;
    uint32_t max_backlog;
};
MudAudio *mud_create(uint32_t max_backlog) {
    MudAudio *s=calloc(1,sizeof(*s));
    if (!s) return NULL;
    atomic_init(&s->read,0); atomic_init(&s->write,0); atomic_init(&s->dropped,0);
    atomic_init(&s->peak_l,0); atomic_init(&s->peak_r,0);
    atomic_init(&s->mic_l,1); atomic_init(&s->mic_r,1);
    atomic_init(&s->out_l,1); atomic_init(&s->out_r,1);
    atomic_init(&s->mute_l,false); atomic_init(&s->mute_r,false); atomic_init(&s->split,false);
    s->max_backlog=max_backlog<256?256:(max_backlog>CAP/2?CAP/2:max_backlog);
    return s;
}
void mud_destroy(MudAudio *s) { free(s); }
static float safe(float x) { return isfinite(x)?x:0; }
static float gain(float db) { return powf(10,fmaxf(-24,fminf(12,safe(db)))/20); }
static float limit(float x) { return fmaxf(-0.70f,fminf(0.70f,safe(x))); }
void mud_configure(MudAudio *s,float ml,float mr,float ol,float or_,bool mute_l,bool mute_r,bool split) {
    atomic_store(&s->mic_l,gain(ml)); atomic_store(&s->mic_r,gain(mr));
    atomic_store(&s->out_l,gain(ol)); atomic_store(&s->out_r,gain(or_));
    atomic_store(&s->mute_l,mute_l); atomic_store(&s->mute_r,mute_r);
    atomic_store(&s->split,split);
}
void mud_push(MudAudio *s,const float *l,const float *r,uint32_t n) {
    if (!l) return;
    uint32_t w=atomic_load_explicit(&s->write,memory_order_relaxed);
    uint32_t read=atomic_load_explicit(&s->read,memory_order_acquire);
    uint32_t room=CAP-(w-read), count=n<room?n:room;
    float peak_l=0,peak_r=0;
    for(uint32_t i=0;i<count;i++){
        float a=safe(l[i]), b=r?safe(r[i]):0;
        s->frame[(w+i)&MASK][0]=a; s->frame[(w+i)&MASK][1]=b;
        peak_l=fmaxf(peak_l,fabsf(a)); peak_r=fmaxf(peak_r,fabsf(b));
    }
    atomic_store(&s->peak_l,peak_l); atomic_store(&s->peak_r,peak_r);
    atomic_store_explicit(&s->write,w+count,memory_order_release);
    if(count<n) atomic_fetch_add(&s->dropped,n-count);
}
void mud_render(MudAudio *s,float *l,float *r,uint32_t n) {
    if (!l) return;
    uint32_t read=atomic_load_explicit(&s->read,memory_order_relaxed);
    uint32_t w=atomic_load_explicit(&s->write,memory_order_acquire);
    uint32_t available=w-read;
    if(available>s->max_backlog && available>n) {
        uint32_t keep=n>s->max_backlog?n:s->max_backlog;
        uint32_t skip=available-keep; read+=skip; available-=skip;
        atomic_fetch_add(&s->dropped,skip);
    }
    float ml=atomic_load(&s->mic_l), mr=atomic_load(&s->mic_r);
    float ol=atomic_load(&s->out_l), or_=atomic_load(&s->out_r);
    bool mute_l=atomic_load(&s->mute_l), mute_r=atomic_load(&s->mute_r);
    bool split=atomic_load(&s->split);
    for(uint32_t i=0;i<n;i++) {
        float a=0,b=0;
        if(i<available) { a=s->frame[(read+i)&MASK][0]; b=s->frame[(read+i)&MASK][1]; }
        a=mute_l?0:a*ml; b=mute_r?0:b*mr;
        // True cross-routing only in split mode: right mic -> left speaker and vice versa.
        l[i]=limit((split?b:a)*ol);
        if(r) r[i]=limit(a*(split?or_:ol));
    }
    atomic_store_explicit(&s->read,read+(n<available?n:available),memory_order_release);
}
float mud_peak(MudAudio *s,int ch) { return atomic_load(ch==0?&s->peak_l:&s->peak_r); }
uint32_t mud_dropped(MudAudio *s) { return atomic_load(&s->dropped); }
