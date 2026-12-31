/* Convert exactly the approved 192-frame, 1280×720, planar YUV420 reel.
 * Stdout is one deterministic, silent Ogg Theora logical stream. */
#include <stdio.h>
#include <stdlib.h>
#include <ogg/ogg.h>
#include <theora/theoraenc.h>
enum { W=1280,H=720,N=192 };
static unsigned char yuv[W * H * 3 / 2];

static void consume(ogg_stream_state *stream, ogg_packet *packet, int flush) {
    ogg_page page;
    if (packet && ogg_stream_packetin(stream,packet)) exit(5);
    while ((flush?ogg_stream_flush:ogg_stream_pageout)(stream,&page)>0) {
        if (fwrite(page.header,1,page.header_len,stdout)!=(size_t)page.header_len) exit(6);
        if (fwrite(page.body,1,page.body_len,stdout)!=(size_t)page.body_len) exit(7);
    }
}

int main(void) {
    ogg_stream_state stream;
    th_info info;
    th_comment meta;
    ogg_packet packet;
    th_info_init(&info);
    info.frame_width=info.pic_width=W;
    info.frame_height=info.pic_height=H;
    info.fps_numerator=24; info.fps_denominator=1;
    info.aspect_numerator=1; info.aspect_denominator=1;
    info.colorspace=TH_CS_UNSPECIFIED;
    info.pixel_fmt=TH_PF_420;
    info.quality=51;
    info.keyframe_granule_shift=5;
    th_enc_ctx *ctx=th_encode_alloc(&info);
    th_info_clear(&info);
    if(!ctx||ogg_stream_init(&stream,0x57435231))return 2;
    th_comment_init(&meta);
    int speed=2;
    th_encode_ctl(ctx,TH_ENCCTL_SET_SPLEVEL,&speed,sizeof speed);
    while(th_encode_flushheader(ctx,&meta,&packet)>0)consume(&stream,&packet,1);
    th_comment_clear(&meta);
    th_ycbcr_buffer image={{W,H,W,yuv},{W/2,H/2,W/2,yuv+W*H},{W/2,H/2,W/2,yuv+W*H*5/4}};
    for(int i=0;i<N;i++){
        if(fread(yuv,1,sizeof yuv,stdin)!=sizeof yuv)return 3;
        if(th_encode_ycbcr_in(ctx,image)<0)return 4;
        while(th_encode_packetout(ctx,i==N-1,&packet)>0)consume(&stream,&packet,0);
    }
    consume(&stream,NULL,1);
    th_encode_free(ctx);ogg_stream_clear(&stream);
    return fgetc(stdin)==EOF&&fflush(stdout)==0?0:8;
}
