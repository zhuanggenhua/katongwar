from PIL import Image
from exposure import stats,compare,linear
assert linear(0)==0 and linear(255)==1 and abs(linear(128)-.21586)<.0001
for val,key in ((0,'near_black'),(255,'near_white')):
    im=Image.new('RGB',(4,4),(val,val,val))
    measured=stats(im,(0,0,2,3))
    assert measured[key]==1 and measured['p50']==val/255 and measured['samples']==6
    data={'size':im.size,'areas':{'test':measured}}
    assert not any(compare(data,data)['test'].values())
for action in (lambda:stats(im,(1,2,9,5)),lambda:compare(data,dict(data,size=(2,4)))):
    try:
        action()
        raise AssertionError('expected bad region or image size')
    except ValueError:
        pass
print('PASS sRGB, exposure extremes, unchanged regions, bounds and viewport rejection')
