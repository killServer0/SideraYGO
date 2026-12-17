#include "mp4_writer.h"
#include <QDir>
#ifdef Q_OS_WIN
#include <qt_windows.h>
#include <codecapi.h>
#include <mfapi.h>
#include <mfidl.h>
#include <mfreadwrite.h>
#include <wrl/client.h>

namespace sidera {
using Microsoft::WRL::ComPtr;
namespace {
bool check(HRESULT result) {
    if(SUCCEEDED(result))return true;
    qWarning("MP4: 0x%08lx",result);
    return false;
}
bool videoType(IMFMediaType* type,GUID format,QSize size,int fps) {
    return check(type->SetGUID(MF_MT_MAJOR_TYPE,MFMediaType_Video))
        && check(type->SetGUID(MF_MT_SUBTYPE,format))
        && check(type->SetUINT32(MF_MT_INTERLACE_MODE,MFVideoInterlace_Progressive))
        && check(MFSetAttributeSize(type,MF_MT_FRAME_SIZE,size.width(),size.height()))
        && check(MFSetAttributeRatio(type,MF_MT_FRAME_RATE,fps,1))
        && check(MFSetAttributeRatio(type,MF_MT_PIXEL_ASPECT_RATIO,1,1));
}
bool audioType(IMFMediaType* type,GUID format,int bytesPerSecond) {
    return check(type->SetGUID(MF_MT_MAJOR_TYPE,MFMediaType_Audio))
        && check(type->SetGUID(MF_MT_SUBTYPE,format))
        && check(type->SetUINT32(MF_MT_AUDIO_NUM_CHANNELS,2))
        && check(type->SetUINT32(MF_MT_AUDIO_SAMPLES_PER_SECOND,Mp4Writer::sampleRate))
        && check(type->SetUINT32(MF_MT_AUDIO_BITS_PER_SAMPLE,16))
        && check(type->SetUINT32(MF_MT_AUDIO_AVG_BYTES_PER_SECOND,bytesPerSecond));
}
}
struct Mp4Writer::Impl {
    bool started=false;
    ComPtr<IMFSinkWriter> sink;
    DWORD video=0,audio=0;
    qint64 index=0;
    int fps=0;
    QSize size;
    ~Impl() {
        sink.Reset();
        if(started)MFShutdown();
    }
    bool write(DWORD stream,const void* data,DWORD length) {
        ComPtr<IMFMediaBuffer> buffer;
        ComPtr<IMFSample> sample;
        BYTE* dest=nullptr;
        if(!check(MFCreateMemoryBuffer(length,&buffer)) || !check(buffer->Lock(&dest,nullptr,nullptr)))return false;
        memcpy(dest,data,length);
        const auto time=index*10000000/fps;
        return check(buffer->Unlock()) && check(buffer->SetCurrentLength(length))
            && check(MFCreateSample(&sample)) && check(sample->AddBuffer(buffer.Get()))
            && check(sample->SetSampleTime(time))
            && check(sample->SetSampleDuration((index+1)*10000000/fps-time))
            && check(sink->WriteSample(stream,sample.Get()));
    }
};
Mp4Writer::Mp4Writer():impl_(std::make_unique<Impl>()){}
Mp4Writer::~Mp4Writer()=default;
bool Mp4Writer::open(const QString& path,QSize size,int bitrate,int fps,int maxQP) {
    auto& d=*impl_;
    if(fps!=30 && fps!=60)return false;
    d.fps=fps;
    // 系统精简版可能缺少媒体组件，延迟加载前先检查。
    for(const auto* dll:{L"mfplat.dll",L"mfreadwrite.dll"}) {
        HMODULE module=LoadLibraryExW(dll,nullptr,LOAD_LIBRARY_SEARCH_SYSTEM32);
        if(!module)return false;
        FreeLibrary(module);
    }
    d.size=size;
    if(!check(MFStartup(MF_VERSION)))return false;
    d.started=true;
    ComPtr<IMFAttributes> attrs,options;
    if(maxQP && (!check(MFCreateAttributes(&options,2))
        || !check(options->SetUINT32(CODECAPI_AVEncVideoMinQP,0))
        || !check(options->SetUINT32(CODECAPI_AVEncVideoMaxQP,maxQP))))return false;
    ComPtr<IMFMediaType> video,outVideo,audio,outAudio;
    return check(MFCreateAttributes(&attrs,1))
        && check(attrs->SetUINT32(MF_SINK_WRITER_DISABLE_THROTTLING,TRUE))
        && check(MFCreateSinkWriterFromURL(QDir::toNativeSeparators(path).toStdWString().c_str(),nullptr,attrs.Get(),&d.sink))
        && check(MFCreateMediaType(&outVideo)) && videoType(outVideo.Get(),MFVideoFormat_H264,size,fps)
        && check(outVideo->SetUINT32(MF_MT_MPEG2_PROFILE,eAVEncH264VProfile_High))
        && check(outVideo->SetUINT32(MF_MT_AVG_BITRATE,bitrate))
        && check(d.sink->AddStream(outVideo.Get(),&d.video))
        && check(MFCreateMediaType(&outAudio)) && audioType(outAudio.Get(),MFAudioFormat_AAC,12000)
        && check(d.sink->AddStream(outAudio.Get(),&d.audio))
        && check(MFCreateMediaType(&video)) && videoType(video.Get(),MFVideoFormat_RGB32,size,fps)
        && check(video->SetUINT32(MF_MT_DEFAULT_STRIDE,size.width()*4))
        && check(d.sink->SetInputMediaType(d.video,video.Get(),options.Get()))
        && check(MFCreateMediaType(&audio)) && audioType(audio.Get(),MFAudioFormat_PCM,sampleRate*4)
        && check(audio->SetUINT32(MF_MT_AUDIO_BLOCK_ALIGNMENT,4))
        && check(d.sink->SetInputMediaType(d.audio,audio.Get(),nullptr))
        && check(d.sink->BeginWriting());
}
bool Mp4Writer::append(const QImage& frame,const QByteArray& pcm) {
    if(!impl_->fps || frame.size()!=impl_->size || frame.depth()!=32 || pcm.size()!=sampleRate/impl_->fps*4)return false;
    if(!impl_->write(impl_->video,frame.constBits(),DWORD(frame.sizeInBytes()))
        || !impl_->write(impl_->audio,pcm.constData(),DWORD(pcm.size())))return false;
    ++impl_->index;
    return true;
}
bool Mp4Writer::finish() {return check(impl_->sink->Finalize());}
}
#endif
