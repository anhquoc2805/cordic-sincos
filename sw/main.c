/******************************************************************************
*
* Copyright (C) 2009 - 2014 Xilinx, Inc.  All rights reserved.
*
* Permission is hereby granted, free of charge, to any person obtaining a copy
* of this software and associated documentation files (the "Software"), to deal
* in the Software without restriction, including without limitation the rights
* to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
* copies of the Software, and to permit persons to whom the Software is
* furnished to do so, subject to the following conditions:
*
* The above copyright notice and this permission notice shall be included in
* all copies or substantial portions of the Software.
*
* Use of the Software is limited solely to applications:
* (a) running on a Xilinx device, or
* (b) that interact with a Xilinx device through a bus or interconnect.
*
* THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
* IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
* FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL
* XILINX  BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY,
* WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF
* OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
* SOFTWARE.
*
* Except as contained in this notice, the name of the Xilinx shall not be used
* in advertising or otherwise to promote the sale, use or other dealings in
* this Software without prior written authorization from Xilinx.
*
******************************************************************************/

/* Vitis 2022.2, MicroBlaze. Liên kết thư viện toán học (-lm).
 * Ngoại vi AXI phải ở vùng không cache. UART Lite là stdout của BSP.
 * Trên kit chỉ cần sao chép tệp main.c này vào src của Empty Application.
 */
#include <stdint.h>
#include <math.h>
#include "xparameters.h"
#include "xil_io.h"
#include "xil_printf.h"
#include "xstatus.h"
#include "xtmrctr.h"

#ifndef CORDIC_BASE
# if defined(XPAR_CORDIC_IP_0_S00_AXI_BASEADDR)
#  define CORDIC_BASE XPAR_CORDIC_IP_0_S00_AXI_BASEADDR
# elif defined(XPAR_CORDIC_IP_0_S_AXI_BASEADDR)
#  define CORDIC_BASE XPAR_CORDIC_IP_0_S_AXI_BASEADDR
# elif defined(XPAR_CORDIC_IP_0_BASEADDR)
#  define CORDIC_BASE XPAR_CORDIC_IP_0_BASEADDR
# else
#  error "Define CORDIC_BASE from Address Editor (or check xparameters.h)"
# endif
#endif
#if defined(XPAR_TMRCTR_0_DEVICE_ID)
# define TIMER_ID XPAR_TMRCTR_0_DEVICE_ID
#elif defined(XPAR_AXI_TIMER_0_DEVICE_ID)
# define TIMER_ID XPAR_AXI_TIMER_0_DEVICE_ID
#else
# error "Missing axi_timer_0 in standalone BSP"
#endif
#define CTRL 0x00u
#define STATUS 0x04u
#define ANGLE 0x08u
#define COS_OUT 0x0cu
#define SIN_OUT 0x10u
#define START 1u
#define SOFT_RST 2u
#define DONE 1u
#define BUSY 2u
#define LIMIT_POLLS 100000u
#define PI_F 3.14159265358979323846f
#define Q 16384.0f
#define LAST 1800
#define SAMPLES (2*LAST+1)
#define BATCH 128
#define TRIALS 7
#define READ_REG(o) Xil_In32((UINTPTR)(CORDIC_BASE)+(o))
#define WRITE_REG(o,v) Xil_Out32((UINTPTR)(CORDIC_BASE)+(o),(u32)(v))

static XTmrCtr timer;
static volatile float input[BATCH], output_c[BATCH], output_s[BATCH];
typedef struct { float peak; double ss; int at; } Stats;

/* Giá trị quy đổi có 8 chữ số thập phân. xil_printf không cần hỗ trợ %f. */
static void fixed8(double a) {
    unsigned v=(unsigned)(a*100000000.0+0.5),d;
    xil_printf("%d.",(int)(v/100000000u));
    for(d=10000000u;d;d/=10u) xil_printf("%d",(int)(v/d%10u));
}
static void show_stats(const char *name,const Stats *r) {
    xil_printf("%s   ",name); fixed8(r->peak); xil_printf("   ");
    fixed8(sqrt(r->ss/SAMPLES)); xil_printf("   %d\r\n",r->at);
}
static void add(Stats *r,float e,int tenth) {
    e=fabsf(e); if(e>r->peak) {r->peak=e; r->at=tenth;}
    r->ss+=(double)e*e;
}
/* Gập trước khi đổi sang Q2.14. Cả hai góc phần tư ngoài chỉ đảo cos. */
static float fold(float a,int *flip) {
    *flip=1;
    if(a>PI_F*0.5f) return PI_F-a;
    if(a< -PI_F*0.5f) return -PI_F-a;
    *flip=0; return a;
}
static int raw_pair(int16_t q,int32_t *c,int32_t *s) {
    unsigned n;
    if(READ_REG(STATUS)&BUSY) return -1;
    WRITE_REG(ANGLE,(uint16_t)q);
    WRITE_REG(CTRL,START);
    for(n=0;n<LIMIT_POLLS;n++) {
        if((READ_REG(STATUS)&(DONE|BUSY))==DONE) {
            *c=(int32_t)READ_REG(COS_OUT); *s=(int32_t)READ_REG(SIN_OUT);
            return 0;
        }
    }
    return -2;
}
static int hw_pair(float a,float *c,float *s) {
    int flip,rc; int32_t x,y;
    float v=fold(a,&flip)*Q;
    int16_t q=(int16_t)(v+(v<0.0f?-0.5f:0.5f));
    rc=raw_pair(q,&x,&y); if(rc) return rc;
    *c=(flip?-x:x)/Q; *s=y/Q; return 0;
}
static int accuracy(void) {
    int i,rc; float a,c,s;
    Stats ec={0},es={0};
    xil_printf("deg  cos_q14  sin_q14\r\n");
    for(i=-LAST;i<=LAST;i++) {
        a=((float)i/(float)LAST)*PI_F;
        rc=hw_pair(a,&c,&s); if(rc) return rc;
        add(&ec,c-cosf(a),i);add(&es,s-sinf(a),i);
        if(i%300==0 || i==450 || i==-450)
            xil_printf("%d  %d  %d\r\n",i/10,(int)(c*Q),(int)(s*Q));
    }
    xil_printf("N=%d  MAX_ABS      RMS          peak_angle(0.1deg)\r\n",SAMPLES);
    show_stats("cos",&ec);show_stats("sin",&es);
    if(ec.peak>4.0f/Q||es.peak>4.0f/Q) return -3;
    xil_printf("ACCURACY PASS (4 LSB)\r\n"); return 0;
}
static uint32_t now(void) {return XTmrCtr_GetValue(&timer,0);}
static int batch(int hw) {
    int i; float a,c,s;
    for(i=0;i<BATCH;i++) {
        a=input[i];
        if(hw) {int rc=hw_pair(a,&c,&s); if(rc) return rc;}
        else {c=cosf(a); s=sinf(a);}
        output_c[i]=c; output_s[i]=s;
    }
    return 0;
}
static uint32_t median(uint32_t *p) {
    int i,j; uint32_t t;
    for(i=1;i<TRIALS;i++) {
        t=p[i]; j=i;
        while(j && p[j-1]>t) {p[j]=p[j-1];j--;}
        p[j]=t;
    }
    return p[TRIALS/2];
}
static int measure(void) {
    uint32_t samples[2][TRIALS],over=UINT32_MAX,t,dt,hw,sw;
    int i,j,path,rc;
    if(XTmrCtr_Initialize(&timer,TIMER_ID)!=XST_SUCCESS) return -4;
    XTmrCtr_SetOptions(&timer,0,XTC_AUTO_RELOAD_OPTION);
    XTmrCtr_SetResetValue(&timer,0,0);
    XTmrCtr_Reset(&timer,0); XTmrCtr_Start(&timer,0);
    for(i=0;i<BATCH;i++) input[i]=((2.0f*i)/(BATCH-1)-1.0f)*PI_F;
    for(i=0;i<2;i++){rc=batch(i);if(rc)return rc;} // làm nóng cache
    for(i=0;i<32;i++) {t=now();dt=now()-t;if(dt<over)over=dt;}
    for(i=0;i<TRIALS;i++) for(j=0;j<2;j++) {
        path=(j+i)&1;  // đổi thứ tự để giảm thiên lệch
        t=now();rc=batch(path);dt=now()-t;
        if(rc) return rc;
        if(dt<=over) return -5;
        samples[path][i]=dt-over;
    }
    XTmrCtr_Stop(&timer,0);
    sw=median(samples[0]); hw=median(samples[1]);
    xil_printf("AXI Timer 0: %d trials, %d pairs/batch, overhead=%u ticks\r\n",TRIALS,BATCH,(unsigned)over);
    xil_printf("path    median_batch_ticks   ticks/pair (rounded)\r\n");
    xil_printf("libm    %u   %u\r\n",(unsigned)sw,(unsigned)((sw+BATCH/2)/BATCH));
    xil_printf("HW+AXI  %u   %u\r\n",(unsigned)hw,(unsigned)((hw+BATCH/2)/BATCH));
    xil_printf("speedup_x1000=%u (libm / HW+AXI)\r\n",(unsigned)(1000.0*sw/hw+0.5));
    xil_printf("%s\r\n",sw>hw?"HW faster":(sw<hw?"libm faster":"Equal ticks"));
    return 0;
}
int main(void) {
    int rc; int32_t c,s;
    xil_printf("\r\nCORDIC Q2.14 base=0x%x\r\n",(unsigned)CORDIC_BASE);
    WRITE_REG(CTRL,SOFT_RST);
    if((READ_REG(STATUS)&3u)!=0u) {xil_printf("FAIL reset\r\n");return 1;}
    rc=raw_pair(-25736,&c,&s);
    if(rc || c!=0 || s!=-16384) {xil_printf("FAIL -90 deg or sign, rc=%d\r\n",rc);return 1;}
    rc=accuracy();
    if(!rc) rc=measure();
    if(rc) {
        xil_printf("FAIL rc=%d status=0x%x\r\n",rc,(unsigned)READ_REG(STATUS));
        WRITE_REG(CTRL,SOFT_RST);return 1;
    }
    xil_printf("END\r\n");return 0;
}
